"""Downloads e conversões em processos próprios (cPanel).

No alojamento partilhado, uma tarefa em segundo plano dentro do processo web pára quando o
pedido acaba. Aqui cada trabalho fica escrito em `downloads/<id>/.task` e é feito por um
processo separado. Há no máximo `slots` processos; cada um esvazia a fila e termina.
Os bloqueios (flock) libertam-se sozinhos se um processo for encerrado, e outro retoma o trabalho.
"""
import fcntl
import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TASK = ".task"
MAX_ATTEMPTS = 3
_children = []  # para recolher os processos que já acabaram


def _lock(path, create=True):
    """Descritor com o ficheiro bloqueado, ou `None` se outro processo o tem."""
    try:
        fd = os.open(path, os.O_RDWR | (os.O_CREAT if create else 0), 0o600)
    except FileNotFoundError:
        return None
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        os.close(fd)
        return None
    return fd


def enqueue(download_dir: Path, job_id: str, kind: str, args: list, priority: bool = False):
    folder = download_dir / job_id
    folder.mkdir(parents=True, exist_ok=True)
    tmp = folder / (TASK + ".tmp")
    tmp.write_text(json.dumps({"kind": kind, "args": args, "attempts": 0}), encoding="utf-8")
    if priority:  # planos pagos passam à frente: a fila é ordenada pela data do ficheiro
        earlier = tmp.stat().st_mtime - 86400
        os.utime(tmp, (earlier, earlier))
    tmp.replace(folder / TASK)


def pending(download_dir: Path):
    """Trabalhos por acabar, do mais antigo para o mais recente."""
    found = []
    for task in download_dir.glob("*/" + TASK):
        try:
            found.append((task.stat().st_mtime, str(task)))
        except OSError:
            continue
    return [Path(name) for _, name in sorted(found)]


def _waiting(download_dir: Path) -> int:
    count = 0
    for task in pending(download_dir):
        fd = _lock(task, create=False)
        if fd is not None:
            count += 1
            os.close(fd)
    return count


def kick(download_dir: Path, slots: int):
    """Lança os processos que faltam para os trabalhos que ninguém está a fazer."""
    _children[:] = [child for child in _children if child.poll() is None]
    waiting = _waiting(download_dir)
    python = Path(sys.prefix) / "bin" / "python"
    for number in range(slots):
        if waiting <= 0:
            break
        fd = _lock(download_dir / f".slot-{number}")
        if fd is None:
            continue
        try:
            with open(HERE / "worker.log", "a") as log:
                # O processo herda o bloqueio: a vaga fica ocupada enquanto ele viver.
                _children.append(subprocess.Popen(
                    [str(python), str(HERE / "workers.py")], cwd=HERE, stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL, stderr=log, start_new_session=True, pass_fds=(fd,),
                    env={**os.environ, "FLW_WORKER": "1", "FLW_SLOT_FD": str(fd),
                         "DOWNLOAD_DIR": str(download_dir), "MAX_PARALLEL": str(slots)}))
            waiting -= 1
        finally:
            os.close(fd)


def _claim(download_dir: Path):
    for task in pending(download_dir):
        fd = _lock(task, create=False)
        if fd is None:
            continue
        if task.exists():
            return task, fd
        os.close(fd)
    return None, None


def main():
    import app as api

    while True:
        task, fd = _claim(api.DOWNLOAD_DIR)
        if task is None:
            break
        job_id = task.parent.name
        try:
            data = json.loads(os.pread(fd, 100_000, 0).decode("utf-8"))
            data["attempts"] += 1
            raw = json.dumps(data).encode("utf-8")
            os.ftruncate(fd, 0)
            os.pwrite(fd, raw, 0)
            if data["attempts"] > MAX_ATTEMPTS:
                api.load_job(job_id)
                api.refund_download(job_id)
                api.save_job(job_id, {"status": "error", "error": "O servidor interrompeu este trabalho várias vezes."})
            else:
                api.run_task(job_id, data["kind"], data["args"])
        except Exception:
            api.app.logger.exception(f"Falha no processo do trabalho {job_id}")
        finally:
            task.unlink(missing_ok=True)
            os.close(fd)

    # Pode ter entrado um trabalho enquanto esta vaga ainda estava ocupada.
    os.close(int(os.environ["FLW_SLOT_FD"]))
    kick(api.DOWNLOAD_DIR, api.MAX_PARALLEL)


if __name__ == "__main__":
    main()
