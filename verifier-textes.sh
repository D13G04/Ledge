#!/bin/zsh
# ./verifier-textes.sh  Après ./construire.sh : chaque texte de l'interface a-t-il sa traduction anglaise ?
# La liste vient du compilateur. Les noms traduits à partir d'une variable (catégories, sections, unités) n'y sont pas.
cd "${0:A:h}"
o="${LEDGE_PRODUITS:-${TMPDIR:-/tmp}/ledge-produits}/Build/Intermediates.noindex/Ledge.build/Debug/Ledge.build/Objects-normal/arm64"
python3 -I -c 'import json,sys,re,glob
c=json.load(open("Ledge/Localizable.xcstrings"))["strings"]; ko=[]
vus={e["key"] for f in glob.glob(sys.argv[1]+"/*.stringsdata") for l in json.load(open(f)).get("tables",{}).values() for e in l}
if not vus: sys.exit("Lance d’abord ./construire.sh")
valeurs=lambda x: [x["stringUnit"]["value"]] if "stringUnit" in x else [v["stringUnit"]["value"] for v in x["variations"]["plural"].values()]
marques=lambda s: re.findall(r"%(?:lld|d|@)", s)
for k in sorted(vus - c.keys()): ko.append("sans traduction : "+k)
for k,v in c.items():
    if "en" not in v["localizations"]: ko.append("sans anglais : "+k); continue
    for t in valeurs(v["localizations"]["en"]):
        if marques(t) != marques(valeurs(v["localizations"].get("fr", v["localizations"]["en"]))[0]): ko.append("valeurs différentes : "+k)
print("\n".join(ko) or "%d textes, tous traduits" % len(vus)); sys.exit(bool(ko))' "$o"
