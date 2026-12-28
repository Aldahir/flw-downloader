"""Pagamentos sem Terminal: cPanel > Setup Python App > "Execute python script".

    admin.py payments
    admin.py approve-payment FLW-XXXXXX
    admin.py reject-payment FLW-XXXXXX --motivo "comprovativo ilegível"
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.chdir(HERE)
os.environ["FLW_MULTIPROCESS"] = "1"  # não dar por perdidos os downloads em curso

from app import app  # noqa: E402

COMMANDS = ("payments", "approve-payment", "reject-payment")
if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
    sys.exit(__doc__)
result = app.test_cli_runner().invoke(args=sys.argv[1:])
print(result.output or result.exception or "Sem pedidos à espera.")
sys.exit(result.exit_code)
