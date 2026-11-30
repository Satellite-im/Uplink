#!/bin/sh
# One round: post a size's bundles to the import page and print the placed ids by page.
#   tool/figma/round.sh <pageId> <bundles.json> <uuid> ...
page=$1; list=$2; shift 2
node tool/figma/send.mjs "$page" "$list" -- "$@" > /dev/null
python3 - "$list" <<'PY'
import json,collections,sys
r=json.load(open('build/figma/last-upload.json')); pages=collections.OrderedDict()
for x in json.load(open(sys.argv[1])): pages.setdefault(x.get('page','kit'),[]).append(r[x['file']])
for p,ids in pages.items(): print(p, json.dumps(ids))
PY
