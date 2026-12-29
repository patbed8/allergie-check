# Food names

`build_food_names.py` builds `iosNative/AllergieCheck/Resources/FoodNames.json`, the list of
derived names used for every food that is not a Health Canada priority allergen.

    curl -O https://raw.githubusercontent.com/openfoodfacts/openfoodfacts-server/main/taxonomies/food/ingredients.txt
    curl -O https://raw.githubusercontent.com/openfoodfacts/openfoodfacts-server/main/taxonomies/additives.txt
    python3 build_food_names.py ingredients.txt additives.txt      # -v lists names worth a look

Corrections and Québec names go in `overrides.json`, never in the generated file.

## Licence

`FoodNames.json` and `overrides.json` form a database adapted from the
[Open Food Facts](https://world.openfoodfacts.org) taxonomies. They are available under the
[Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/), not under the
MIT licence of the code.
