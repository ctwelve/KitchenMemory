# Kitchen Memory
# Copyright © 2026 the Kitchen Memory contributors.
# SPDX-License-Identifier: MIT

import json
from pathlib import Path
import sys
from zipfile import ZipFile

root = Path(sys.argv[1])
recipe, revision, component, pin = (root / "ids").read_text().split()
with ZipFile(root / "Recipe.zip") as archive:
    files = [entry.filename for entry in archive.infolist() if not entry.is_dir()]
    manifest, = [name for name in files if Path(name).name == "recipe.json"]
    data = archive.read(manifest)
    assert b"secret-location" not in data and b"never-export-source-payload" not in data
    doc = json.loads(data)
    assert doc["version"] == 1 and doc["scope"] == "selectedRecipeRevision"
    assert doc["recipeID"] == recipe and doc["revisionID"] == revision
    assert doc["title"] == "Crème brûlée 🥄"
    assert doc["ingredientSections"][0]["ingredients"][0]["originalText"] == "une pincée de sel"
    assert doc["components"][0]["recipeID"] == component and doc["components"][0]["revisionID"] == pin
    assert doc["components"][0]["quantity"]["originalText"] == "as needed"
    claim, = doc["claims"]
    assert claim["wording"] == "Vegetarian" and claim["needsReview"] and claim["suppliedBy"]
    assert "sourceCapture" in doc["omitted"] and "sessionHistory" in doc["omitted"]
    assert not {"sessionSource", "sourceCapture", "kitchenID", "ownerID", "drafts"} & doc.keys()
    photo, missing, invalid = doc["media"]
    assert missing["omission"] == "missing" and invalid["omission"] == "invalid"
    image = str(Path(manifest).parent / photo["file"])
    assert sorted(files) == sorted([manifest, image])
    assert archive.read(image).startswith(b"\xff\xd8\xff")
print("Verified exported identities, wording, claim review, media, omissions and cancellation.")
