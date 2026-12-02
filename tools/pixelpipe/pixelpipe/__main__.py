"""`python -m pixelpipe`: só delega ao CLI."""

import sys

from pixelpipe.cli import main

if __name__ == "__main__":
    sys.exit(main())
