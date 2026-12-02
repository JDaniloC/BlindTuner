"""Receitas: cada uma transforma um item do batch spec em PNG(s) + entradas de manifest."""

from typing import Callable

from pixelpipe.recipes import character_sheet
from pixelpipe.recipes.common import RecipeResult, RunContext

RECIPES: dict[str, Callable[[dict, RunContext], RecipeResult]] = {
    "character_sheet": character_sheet.run,
}

__all__ = ["RECIPES", "RecipeResult", "RunContext"]
