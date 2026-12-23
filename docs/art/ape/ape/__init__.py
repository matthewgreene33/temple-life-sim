"""Great Ape, built on the Great Tortoise's renderer (its camera, marcher, occlusion and eye method)."""
import os, sys

TORTOISE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'tortoise', 'rim_finished'))
if TORTOISE not in sys.path:
    sys.path.insert(0, TORTOISE)
