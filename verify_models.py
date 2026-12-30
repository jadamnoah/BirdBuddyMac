#!/usr/bin/env python3
"""Dev check (not needed to build/run the app).

Validates, against a local pybirdbuddy checkout (default ../pybirdbuddy):
1. Queries.swift GraphQL documents are byte-identical to pybirdbuddy's.
2. Swift model field names cover every key in pybirdbuddy's test fixtures
   for the payloads this app decodes (me/feeders, collections, new
   postcards, reanalyze, postcard collect), with matching JSON types.
Usage: python3 verify_models.py [path-to-pybirdbuddy]
"""
import json, re, sys
from pathlib import Path

here = Path(__file__).resolve().parent
py = Path(sys.argv[1]) if len(sys.argv) > 1 else here.parent / "pybirdbuddy"
sys.path.insert(0, str(py))
from birdbuddy.queries import auth, me, birds  # noqa: E402

expected = {
    "signIn": auth.SIGN_IN, "refreshAuthToken": auth.REFRESH_AUTH_TOKEN,
    "me": me.ME, "feed": me.FEED, "collections": me.COLLECTIONS,
    "collectionsMedia": me.COLLECTIONS_MEDIA,
    "postcardReanalyze": birds.POSTCARD_REANALYZE,
    "postcardCollect": birds.POSTCARD_COLLECT,
}
swift = (here / "Sources/BirdBuddyMac/Queries.swift").read_text()
found = dict(re.findall(r'static let (\w+) = """\n(.*?)\n"""', swift, re.S))
assert set(found) == set(expected), (set(found), set(expected))
for name, query in expected.items():
    assert found[name] == query, f"{name} differs from pybirdbuddy"
print(f"OK queries: {len(expected)} GraphQL documents byte-identical to pybirdbuddy")

# Field sets mirrored from Sources/BirdBuddyMac/Models.swift
FIELDS = {
    "user": {"id","name","email","avatarUrl","signInType","__typename"},
    "feeder": {"id","name","state","battery","food","signal","temperature",
               "firmwareVersion","availableFirmwareVersion","serialNumber",
               "offGrid","audioEnabled","powerProfile","location",
               "locationCity","locationCountry","ownerName","__typename",
               # selected by ME/SIGN_IN but intentionally not decoded:
               "invitationsAvailable","presenceUpdatedAt","members",
               "frequency","lowBatteryNotification","lowFoodNotification",
               "invitations"},
    "battery": {"charging","percentage","state","__typename"},
    "food": {"state","__typename"},
    "signal": {"state","value","__typename"},
    "temperature": {"value","__typename"},
    "location": {"city","country","__typename"},
    "species": {"id","name","iconUrl","__typename","isUnofficialName","mapUrl"},
    "media": {"id","createdAt","thumbnailUrl","contentUrl","__typename"},
    "collectionMedia": {"id","feederName","liked","likes","isShared",
                        "locationCity","locationCountry","owning","ownerName",
                        "origin","media","__typename"},
    "collection": {"id","species","coverCollectionMedia","markedAsNew",
                   "visitsAllTime","visitLastTime","previewMedia","__typename"},
    "feedItem": {"id","createdAt","expiresAt","hasNewSpecies",
                 "hasMysteryVisitor","medias","species","media","collection",
                 "numberOfLikes","feeder","feederName","approvedByUsername",
                 "declinedByUsername","removedByUsername","__typename",
                 # collect-only extras, intentionally not decoded:
                 "inferenceExecutionMode","inferenceType",
                 "mediaSpeciesNameIdentificationConfidenceLevel",
                 "mediaSpeciesAssignedName"},
    "analysis": {"id","createdAt","inferenceConfidenceLevel","feeder","medias",
                 "sightingReportPreview","__typename",
                 "inferenceExecutionMode","inferenceType",
                 "reanalyzeAvailability"},
}

def check(kind, obj):
    extra = set(obj) - FIELDS[kind]
    assert not extra, f"{kind}: fixture keys not in Swift model: {extra}"

fx = py / "tests/fixtures"
api = json.loads((fx / "api_payloads.json").read_text())
collect = json.loads((fx / "collect_flow.json").read_text())

check("user", api["me"]["user"])
for feeder in api["me"]["feeders"] + list(collect["feeders"].values()):
    check("feeder", feeder)
    for sub in ("battery", "food", "signal", "temperature", "location"):
        if isinstance(feeder.get(sub), dict):
            check(sub, feeder[sub])
    assert isinstance(feeder["battery"]["percentage"], int)
    assert isinstance(feeder["battery"]["charging"], bool)
    assert isinstance(feeder["signal"]["value"], int)

for col in api["collections"]:
    check("collection", col)
    if col.get("species"): check("species", col["species"])
    check("collectionMedia", col["coverCollectionMedia"])
    check("media", col["coverCollectionMedia"]["media"])
    for prev in col.get("previewMedia") or []:
        check("collectionMedia", prev)
        check("media", prev["media"])  # preview media: thumbnail only, no id
    assert isinstance(col["visitsAllTime"], int)

for item in api["new_postcards"] + collect["new_postcards"]:
    check("feedItem", item)
    assert item["__typename"] == "FeedItemNewPostcard"
    assert "medias" not in item and "species" not in item  # identify needed

for entry in collect["reanalyze"].values():
    updated = entry["inferenceExternalPostcardReanalyze"]["updatedFeedItem"]
    check("analysis", updated)
    for media in updated["medias"]:
        check("media", media)
        assert media["__typename"] in ("MediaImage", "MediaVideo")
    for sighting in updated["sightingReportPreview"]["sightings"]:
        assert sighting["__typename"] in (
            "SightingRecognizedBird", "SightingRecognizedBirdUnlocked")
        check("species", sighting["species"])

collected = collect["postcard_collect"]["postcardCollect"]["collectedPostcard"]
check("feedItem", collected)
for sp in collected["species"]: check("species", sp)
for media in collected["medias"]: check("media", media)
print("OK models: fixture keys/types covered by Swift models "
      "(me, feeders, collections, new postcards, reanalyze, collect)")
