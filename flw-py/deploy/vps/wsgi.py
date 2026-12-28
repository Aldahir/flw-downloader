"""Entrada da API no VPS (gunicorn atrás do nginx)."""
from werkzeug.middleware.proxy_fix import ProxyFix

from app import app as application

# O nginx é o único que fala com o gunicorn: confiar no IP e no https que ele indica.
application.wsgi_app = ProxyFix(application.wsgi_app, x_for=1, x_proto=1, x_host=1)
