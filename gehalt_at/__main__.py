"""Entry point for `python3 -m gehalt_at`."""

from __future__ import annotations

import sys

from gehalt_at.cli import main as cli_main
from gehalt_at.server import main as server_main


def main() -> int:
    if len(sys.argv) > 1 and sys.argv[1] == "--serve":
        return server_main(sys.argv[2:])
    return cli_main(sys.argv[1:])


if __name__ == "__main__":
    raise SystemExit(main())
