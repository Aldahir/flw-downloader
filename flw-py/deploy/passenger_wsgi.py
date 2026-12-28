"""Ponto de entrada da API no cPanel (Setup Python App / Phusion Passenger)."""
import faulthandler
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.chdir(HERE)
os.environ["FLW_MULTIPROCESS"] = "1"

from app import app  # noqa: E402

# Se um pedido demorar mais de 45 s, grava em hang.log a linha onde está parado (sem dados do pedido).
HANG_LOG = open(os.path.join(HERE, "hang.log"), "a")


def application(environ, start_response):
    faulthandler.dump_traceback_later(45, file=HANG_LOG)
    try:
        return app(environ, start_response)
    finally:
        faulthandler.cancel_dump_traceback_later()
