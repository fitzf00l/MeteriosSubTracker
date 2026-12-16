import fs from "fs";

const path =
  "C:/Program Files (x86)/World of Warcraft/_retail_/Logs/WoWCombatLog-102326_180633.txt";
const text = fs.readFileSync(path, "utf8");
const lines = text.split(/\r?\n/);
const player = "Meterio-Whisperwind-US";

const genIds = new Set([185438, 53, 197835, 114014, 1833, 426573, 212743]);
const spendIds = new Set([
  2098, 328530, 280719, 319175, 1943, 5171, 408, 441776, 441144, 282449,
]);

function classify(id, name) {
  if (id === 185313 || id === 185422) return null;
  if (genIds.has(id) || /Shadowstrike|Backstab|Shuriken|Cheap|Goremaw/i.test(name))
    return "gen";
  if (
    spendIds.has(id) ||
    /Eviscerate|Secret|Black Powder|Rupture|Slice|Kidney|Coup/i.test(name)
  )
    return "spend";
  return null;
}

let inDance = false;
const dances = [];

for (const line of lines) {
  if (!line.includes(player)) continue;

  if (line.includes("SPELL_AURA_APPLIED") && line.includes('"Shadow Dance"') && line.includes(",185422,")) {
    inDance = true;
    dances.push({ start: line.substring(0, 28), casts: [] });
    continue;
  }
  if (line.includes("SPELL_AURA_REMOVED") && line.includes('"Shadow Dance"') && line.includes(",185422,")) {
    inDance = false;
    continue;
  }

  if (!inDance || !line.includes("SPELL_CAST_SUCCESS")) continue;

  const sm = line.match(
    /SPELL_CAST_SUCCESS,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,(\d+),"([^"]+)"/,
  );
  if (!sm) continue;
  const id = Number(sm[1]);
  const name = sm[2];
  const kind = classify(id, name);
  if (!kind) continue;
  dances[dances.length - 1].casts.push({ id, name, kind, t: line.substring(11, 23) });
}

console.log("Dances:", dances.length);
for (let i = 0; i < Math.min(4, dances.length); i++) {
  const d = dances[i];
  const gens = d.casts.filter((c) => c.kind === "gen");
  const spends = d.casts.filter((c) => c.kind === "spend");
  console.log(`Dance ${i + 1} ${d.start} gen ${gens.length} spend ${spends.length}`);
  const uniq = new Map();
  for (const c of d.casts) uniq.set(c.id, (uniq.get(c.id) || 0) + 1);
  console.log(
    "  spells",
    [...uniq.entries()]
      .sort((a, b) => b[1] - a[1])
      .map(([id, n]) => `${id} x${n}`)
      .join(", "),
  );
}

const allIds = new Map();
for (const line of lines) {
  if (!line.includes(player) || !line.includes("SPELL_CAST_SUCCESS")) continue;
  const sm = line.match(
    /SPELL_CAST_SUCCESS,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,[^,]+,(\d+),"([^"]+)"/,
  );
  if (sm) {
    const key = `${sm[1]} ${sm[2]}`;
    allIds.set(key, (allIds.get(key) || 0) + 1);
  }
}
console.log("\nAll player SPELL_CAST_SUCCESS:");
console.log(
  [...allIds.entries()]
    .sort((a, b) => b[1] - a[1])
    .map(([k, n]) => `${k} = ${n}`)
    .join("\n"),
);
