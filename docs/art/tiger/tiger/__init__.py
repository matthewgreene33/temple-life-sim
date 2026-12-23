"""Great Tiger on the Great Tortoise's renderer, by way of the Great Ape (same camera, marcher, fur,
material library). The Ape package is imported, never modified."""
import os, sys

APE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'ape'))
if APE not in sys.path:
    sys.path.insert(0, APE)
import ape  # noqa: E402,F401  (puts the Tortoise renderer on the path)
