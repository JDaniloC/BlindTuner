"""Receitas: cada uma transforma um item do batch spec em PNG(s) + entradas de manifest."""

from typing import Callable

from pixelpipe.recipes import breath_from_idle, bust, cena, character_sheet, floor_atlas, portrait, prop, walk_from_idle
from pixelpipe.recipes.common import RecipeResult, RunContext

RECIPES: dict[str, Callable[[dict, RunContext], RecipeResult]] = {
    "breath_from_idle": breath_from_idle.run,
    "bust": bust.run,
    "cena": cena.run,
    "character_sheet": character_sheet.run,
    "floor_atlas": floor_atlas.run,
    "portrait": portrait.run,
    "prop": prop.run,
    "walk_from_idle": walk_from_idle.run,
}

__all__ = ["RECIPES", "RecipeResult", "RunContext"]
