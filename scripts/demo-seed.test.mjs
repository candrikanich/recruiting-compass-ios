// The demo seeds feed public App Store screenshots: no real college, no outcome, no price.
//   node --test scripts/demo-seed.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");

// The app's own bundled NCAA directory. "Stanford University" is also searched as "Stanford".
const realSchools = ["d1", "d2", "d3"].flatMap((division) =>
  JSON.parse(read(`../TheRecruitingCompass/TheRecruitingCompass/Resources/ncaa_${division}.json`)),
);
const shortName = (name) => name.replace(/^(The )?University of /, "").replace(/ (University|College)$/, "");
const realNames = [...new Set(realSchools.flatMap(({ name }) => [name, shortName(name)]))]
  .filter((name) => name.length >= 5);

const seeds = ["seed-demo-screenshots.ts", "seed-demo-marketing.ts"].map((file) => ({
  file,
  code: read(`./${file}`).replace(/^\s*\/\/.*$/gm, ""),
}));

test("the directory the check reads is populated", () => {
  assert.ok(realNames.length > 500, `only ${realNames.length} names`);
});

for (const { file, code } of seeds) {
  test(`${file} names no real college`, () => {
    const quoted = [...code.matchAll(/"([^"\n]*)"/g)].map((match) => match[1]);
    const found = realNames.filter((name) =>
      quoted.some((text) => new RegExp(`(^|\\W)${name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(\\W|$)`).test(text)),
    );
    assert.deepEqual(found, []);
  });

  test(`${file} shows no outcome or price`, () => {
    const found = code.match(/offer_received|committed|scholarship|official_visit"(?<!unofficial_visit")|tuition|inbound",|from\("offers"\)\s*\.insert/gi);
    assert.deepEqual(found, null);
  });
}
