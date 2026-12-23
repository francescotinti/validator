#!/usr/bin/env python3
"""Writes src/main/pascal/validator.tlds.pas from the list of top-level domains of IANA.

    curl -o tlds.txt https://data.iana.org/TLD/tlds-alpha-by-domain.txt
    python3 tools/tlds.py tlds.txt

The first line of the file says its version and date; both go into the unit."""
import re
import sys

lines = open(sys.argv[1], encoding="ascii").read().split("\n")
header = lines[0].lstrip("# ").strip()
names = [line.strip().lower() for line in lines[1:] if line.strip() and not line.startswith("#")]
for name in names:
    if not re.fullmatch(r"[a-z0-9-]{2,63}", name):
        sys.exit("not a top-level domain: " + name)
rows, row = [], ""
for name in names:
    if len(row) + len(name) + 1 > 96:
        rows.append(row)
        row = ""
    row += name + " "
rows.append(row.rstrip())
body = "\n    + ".join("'" + text + "'" for text in rows)
unit = f"""(* The top-level domains, from the list of IANA. Written by tools/tlds.py: do not edit by hand.
   {header} *)
unit validator.tlds;

interface

uses
  SysUtils;

const
  (* what the first line of the list of IANA said *)
  TldListVersion = '{header}';
  TldListCount = {len(names)};

(* True when Name is a top-level domain of the list. Name is in ASCII and lowercase: 'it', 'museum',
   'xn--p1ai'. *)
function IsListedTld(const Name: string): Boolean;

implementation

const
  Names = {body};

function IsListedTld(const Name: string): Boolean;
begin
  Result := (Name <> '') and (Pos(' ', Name) < 0) and (Pos(' ' + Name + ' ', ' ' + Names + ' ') >= 0);
end;

end.
"""
open("src/main/pascal/validator.tlds.pas", "w", encoding="ascii").write(unit)
print(len(names), "names;", header)
