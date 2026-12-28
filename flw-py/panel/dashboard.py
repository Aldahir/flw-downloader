"""Dashboard com números atualizados a cada poucos segundos (o alojamento não aceita WebSockets)."""
from datetime import timedelta

from flask import jsonify

import billing
import store

DAYS = 14


def _series(db, sql, today, params=()):
    """Um valor por dia nos últimos 14 dias, com zeros nos dias sem nada."""
    found = {str(r["d"]): float(r["n"]) for r in db(sql, params, "all")}
    days = [today - timedelta(days=i) for i in range(DAYS - 1, -1, -1)]
    return [{"label": d.strftime("%d/%m"), "value": found.get(d.isoformat(), 0)} for d in days]


def snapshot(panel):
    db = panel.db
    billing.load(db)
    today = store.to_local(store.now()).date()
    since = today - timedelta(days=DAYS - 1)

    def count(sql, params=()):
        return int(db(sql, params, "one")["n"] or 0)

    cards = [
        ("Utilizadores", count("SELECT COUNT(*) AS n FROM users")),
        ("Novos (7 dias)", count("SELECT COUNT(*) AS n FROM users WHERE created_at > NOW() - INTERVAL 7 DAY")),
        ("Ativos hoje", count("SELECT COUNT(DISTINCT user_hash) AS n FROM usage_days WHERE day = %s", (today,))),
        ("Downloads hoje", count("SELECT COUNT(*) AS n FROM download_jobs WHERE created_at >= CURDATE()")),
        ("A descarregar", count("SELECT COUNT(*) AS n FROM download_jobs WHERE status IN "
                                "('queued', 'starting', 'downloading', 'processing')")),
        ("Falhas hoje", count("SELECT COUNT(*) AS n FROM download_jobs WHERE status = 'error' "
                              "AND created_at >= CURDATE()")),
        ("Pagamentos à espera", count("SELECT COUNT(*) AS n FROM payment_requests WHERE status = 'pending'")),
        ("Recebido (30 dias, Kz)", count("SELECT COALESCE(SUM(amount_kz), 0) AS n FROM payment_requests "
                                         "WHERE status = 'approved' AND reviewed_at > UTC_TIMESTAMP() "
                                         "- INTERVAL 30 DAY")),
        ("Planos pagos ativos", count("SELECT COUNT(DISTINCT user_id) AS n FROM subscriptions WHERE status = "
                                      "'active' AND plan <> 'free' AND (renews_at IS NULL OR renews_at > "
                                      "UTC_TIMESTAMP())")),
        ("Mensagens por tratar", count("SELECT COUNT(*) AS n FROM contact_messages WHERE status = 'new'")),
    ]
    plans = db("SELECT plan, COUNT(DISTINCT user_id) AS n FROM subscriptions WHERE status = 'active' AND plan <> "
               "'free' AND (renews_at IS NULL OR renews_at > UTC_TIMESTAMP()) GROUP BY plan", (), "all")
    charts = {
        "Downloads por dia": _series(db, "SELECT DATE(created_at) AS d, COUNT(*) AS n FROM download_jobs "
                                         "WHERE created_at >= %s GROUP BY d", today, (since,)),
        "Contas novas por dia": _series(db, "SELECT DATE(created_at) AS d, COUNT(*) AS n FROM users "
                                            "WHERE created_at >= %s GROUP BY d", today, (since,)),
        "Utilizadores ativos por dia": _series(db, "SELECT day AS d, COUNT(DISTINCT user_hash) AS n FROM "
                                                   "usage_days WHERE day >= %s GROUP BY day", today, (since,)),
        "Recebido por dia (Kz)": _series(db, "SELECT DATE(reviewed_at) AS d, SUM(amount_kz) AS n FROM "
                                             "payment_requests WHERE status = 'approved' AND reviewed_at >= %s "
                                             "GROUP BY d", today, (since,)),
        "Planos pagos": [{"label": billing.BY_ID.get(r["plan"], {}).get("label", r["plan"]), "value": int(r["n"])}
                         for r in plans],
    }
    recent = db("SELECT j.title, j.url, j.status, j.created_at, u.email FROM download_jobs j "
                "LEFT JOIN users u ON u.app_id = j.user_id ORDER BY j.created_at DESC LIMIT 10", (), "all")
    return {
        "cards": [{"label": k, "value": v} for k, v in cards],
        "charts": [{"title": k, "points": v} for k, v in charts.items()],
        "recent": [[r["created_at"].strftime("%d/%m %H:%M"), r["email"] or "—",
                    (r["title"] or r["url"] or "—")[:80], r["status"]] for r in recent],
        "updated": store.to_local(store.now()).strftime("%H:%M:%S"),
    }


def routes(panel):
    @panel.route("/", "dashboard")
    def home():
        return panel.page("dashboard", "home", health=panel.health())

    @panel.route("/live", "dashboard")
    def live():
        return jsonify(snapshot(panel))
