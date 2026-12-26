# Marketing clips

`MarketingClipRecorderTests` drives slow, camera-friendly flows in the simulator and
`scripts/record-marketing-clips.sh` records each one with `simctl io recordVideo`. Everything runs
against a throwaway **local** Supabase stack seeded with fictional people. Never point it at QA or
production.

| Clip | Shows |
|---|---|
| `clip-v1-tour` | Dashboard → Schools → a school's detail and coaches |
| `clip-coaches` | Coaches list → a coach's interaction log |
| `clip-v3-calendar` | Recruiting calendar widget → Deadlines |
| `clip-add-school` | Search the college database, pick a result, save |
| `clip-add-coach` | Add a coach to a school |
| `clip-email-coach` | Email a coach from a template, up to the preview the coach receives |
| `clip-add-event` | Add an unofficial visit, then the events calendar |
| `clip-public-profile` | Add a value and an award to the public profile, then its coach-facing preview |
| `clip-v2-forwarded-email` | Confirm a forwarded coach email into the interaction log |

The feature clips and `clip-v2-forwarded-email` create or consume data: reseed before re-recording them.

## Record

```bash
# 1. Throwaway stack on its own ports (from the web repo; keeps clear of CI's 4532x and the nightly's 4632x)
E2E_SUPABASE_PROJECT_ID=rc-clips E2E_SUPABASE_PORT_PREFIX=468 E2E_SUPABASE_WORKDIR=/tmp/rc-clips \
  scripts/e2e/local-supabase.sh start

# 2. Seed the demo family (from this repo's scripts/; standard local demo service key from `... env`)
SUPABASE_URL=http://127.0.0.1:46821 SUPABASE_SERVICE_ROLE_KEY=<local service key> \
  npx tsx seed-demo-screenshots.ts && npx tsx seed-demo-marketing.ts

# 3. Web API on :3003 (college search, templates) — a web worktree whose .env points at the stack:
#    NUXT_PUBLIC_SUPABASE_URL / SUPABASE_URL, NUXT_PUBLIC_SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY,
#    NUXT_COLLEGE_SCORECARD_API_KEY, plus any local value for CRON_SECRET and NUXT_ADMIN_TOKEN_SECRET.
npx nuxt dev --port 3003

# 4. Record (all clips, or a comma-separated subset)
TEST_RUNNER_E2E_SUPABASE_URL=http://127.0.0.1:46821 TEST_RUNNER_E2E_SUPABASE_ANON_KEY=<local anon key> \
  scripts/record-marketing-clips.sh <simulator-udid> ~/Movies/clips clip-add-school,clip-add-coach
```

`<output-dir>/raw` holds the untouched recordings; `<output-dir>/<clip>.mp4` has XCUITest's frozen
waits shortened by `scripts/tighten-clip.swift`. A failed element lookup writes `debug-*.png` and
`debug-*.txt` (screen + hierarchy) to the marker directory.

Clips are raw portrait screen captures with the status bar pinned to 9:41. Captions, zooms and the
end card are added in an editor (Screen Studio, CapCut). User-facing copy says "The Recruiting
Compass", never the abbreviation.
