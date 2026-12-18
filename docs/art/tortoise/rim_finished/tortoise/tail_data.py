"""Shared independent tail profile definition."""
from dataclasses import dataclass

@dataclass(frozen=True)
class Tail:
    title: str
    points: tuple
    radii: tuple
    treatment: str = 'smooth'
    flatten: float = 1.
    detail: float = 1.

