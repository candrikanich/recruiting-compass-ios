import { createClient } from "@supabase/supabase-js";
import { crestDataUrl, type Crest } from "./demo-logo.ts";

// Layers marketing-video extras on top of `seed-demo-screenshots.ts` (run that first): a longer
// school list, second coaches, a richer interaction log, family deadlines and two forwarded
// coach-email drafts. LOCAL Supabase only; all people are fictional. Idempotent.

const SUPABASE_URL = process.env.SUPABASE_URL ?? "http://127.0.0.1:54321";
const SERVICE_ROLE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!SERVICE_ROLE_KEY) {
  console.error("SUPABASE_SERVICE_ROLE_KEY is required (`supabase status -o env`)");
  process.exit(1);
}
const LOOPBACK_HOSTS = new Set(["localhost", "127.0.0.1", "[::1]"]);
const isLoopback = (raw: string): boolean => {
  try {
    return LOOPBACK_HOSTS.has(new URL(raw).hostname);
  } catch {
    return false;
  }
};
if (!isLoopback(SUPABASE_URL)) {
  console.error(`Refusing non-local target: ${SUPABASE_URL}`);
  process.exit(1);
}

const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
  auth: { autoRefreshToken: false, persistSession: false },
});

const dayOffset = (days: number): string => {
  const d = new Date();
  d.setDate(d.getDate() + days);
  return d.toISOString().slice(0, 10);
};
const isoOffset = (days: number, hour = 15): string => {
  const d = new Date();
  d.setDate(d.getDate() + days);
  d.setHours(hour, 0, 0, 0);
  return d.toISOString();
};

function must<T>(label: string, result: { data: T | null; error: { message: string } | null }): T {
  if (result.error || result.data === null) {
    console.error(`${label} failed:`, result.error?.message);
    process.exit(1);
  }
  return result.data;
}

async function userIdFor(email: string): Promise<string> {
  const row = must(`user ${email}`, await supabase.from("users").select("id").eq("email", email).single());
  return row.id as string;
}

type ExtraSchool = {
  name: string; city: string; state: string; division: string; conference: string;
  status: string; fit_tier: string; website: string; why_program: string; crest: Crest; colour: string;
  pros: string[]; cons: string[];
  coach: { first: string; last: string; role: "head" | "recruiting" | "assistant" };
};

const EXTRA_SCHOOLS: ExtraSchool[] = [
  { name: "Marigold Creek University", city: "Lake Toxaway", state: "NC", division: "D1", conference: "Copperleaf", status: "interested", fit_tier: "reach", website: "https://marigoldcreek.example", crest: "diamond", colour: "#b0620f", why_program: "Big-time atmosphere two hours from home.", pros: ["Great facilities", "Close to home"], cons: ["Large roster"], coach: { first: "Brent", last: "Hollowell", role: "recruiting" } },
  { name: "Cobblestone Point University", city: "Edenton", state: "NC", division: "D1", conference: "Lantern", status: "interested", fit_tier: "safety", website: "https://cobblestonepoint.example", crest: "stripes", colour: "#20504f", why_program: "Beautiful campus and early playing time.", pros: ["Small classes", "Walkable campus"], cons: ["Smaller budget"], coach: { first: "Nate", last: "Pemberwick", role: "head" } },
  { name: "Tamarack Crest College", city: "Landrum", state: "SC", division: "D1", conference: "Lantern", status: "contacted", fit_tier: "safety", website: "https://tamarackcrest.example", crest: "ring", colour: "#6b2d2d", why_program: "Friendly town and a program that develops pitchers.", pros: ["Pitching development", "Friendly town"], cons: ["Less exposure"], coach: { first: "Luis", last: "Wintergarden", role: "recruiting" } },
];

const SECOND_COACHES: { school: string; first: string; last: string; role: "head" | "recruiting" | "assistant" }[] = [
  { school: "Larkspur Ridge University", first: "Derek", last: "Umberfield", role: "recruiting" },
  { school: "Copper Hollow College", first: "Alan", last: "Kettleby", role: "head" },
  { school: "Bramblewood State University", first: "Chris", last: "Oakhurst", role: "assistant" },
];

const email = (first: string, last: string) => `${first.toLowerCase()}.${last.toLowerCase()}@example.edu`;

async function seedExtraSchoolsAndCoaches(parentId: string, familyId: string) {
  const schools = must("extra schools", await supabase.from("schools").insert(
    EXTRA_SCHOOLS.map(({ coach: _coach, crest, colour, ...s }) => ({
      ...s, favicon_url: crestDataUrl(crest, colour), user_id: parentId, family_unit_id: familyId, location: `${s.city}, ${s.state}`,
      fit_reason: "Added after the summer showcase circuit.",
    }))
  ).select("id, name"));

  const all = must("schools", await supabase.from("schools").select("id, name").eq("family_unit_id", familyId));
  const schoolId = (name: string) => all.find((s) => s.name === name)!.id as string;

  must("extra coaches", await supabase.from("coaches").insert([
    ...EXTRA_SCHOOLS.map((s) => ({
      school_id: schools.find((row) => row.name === s.name)!.id, user_id: parentId, family_unit_id: familyId,
      role: s.coach.role, first_name: s.coach.first, last_name: s.coach.last,
      email: email(s.coach.first, s.coach.last), last_contact_date: dayOffset(-5),
    })),
    ...SECOND_COACHES.map((c) => ({
      school_id: schoolId(c.school), user_id: parentId, family_unit_id: familyId,
      role: c.role, first_name: c.first, last_name: c.last, email: email(c.first, c.last),
      last_contact_date: dayOffset(-10),
    })),
  ]).select("id"));

  const coaches = must("coaches", await supabase.from("coaches")
    .select("id, first_name, last_name, school_id").eq("family_unit_id", familyId));
  const coachId = (last: string) => coaches.find((c) => c.last_name === last)!.id as string;
  return { schoolId, coachId };
}

type Ids = Awaited<ReturnType<typeof seedExtraSchoolsAndCoaches>>;

// Deepens Coach Thornquist's log and gives the new schools some history. Outbound only: see the base seed.
async function seedExtraInteractions(playerId: string, familyId: string, ids: Ids) {
  const rows = [
    ["Larkspur Ridge University", "Thornquist", "text", "outbound", "Confirming my visit plans", "Sent the dates we could visit.", "neutral", -1],
    ["Larkspur Ridge University", "Thornquist", "email", "outbound", "Winter grades", "Sent my updated transcript.", "positive", -12],
    ["Larkspur Ridge University", "Thornquist", "showcase", "outbound", "Showcase schedule", "Shared where and when I pitch next.", "neutral", -40],
    ["Larkspur Ridge University", "Umberfield", "email", "outbound", "Question about camp", "Asked what to bring to the prospect camp.", "neutral", -4],
    ["Copper Hollow College", "Kettleby", "phone_call", "outbound", "Called about the pitching staff", "Asked how the staff develops young pitchers.", "neutral", -5],
    ["Marigold Creek University", "Hollowell", "camp", "outbound", "Marigold Creek prospect camp", "Threw a clean inning and sent video after.", "positive", -25],
    ["Cobblestone Point University", "Pemberwick", "email", "outbound", "Camp question", "Asked about spring camp dates.", "neutral", -7],
    ["Tamarack Crest College", "Wintergarden", "email", "outbound", "Intro and highlight video", "Sent the spring schedule and new bullpen video.", "neutral", -16],
  ] as const;
  must("extra interactions", await supabase.from("interactions").insert(
    rows.map(([school, coach, type, direction, subject, content, sentiment, days]) => ({
      school_id: ids.schoolId(school), coach_id: ids.coachId(coach),
      type, direction, subject, content, sentiment,
      occurred_at: isoOffset(days), logged_by: playerId, family_unit_id: familyId,
    }))
  ).select("id"));
}

async function seedDeadlines(playerId: string, familyId: string, ids: Ids) {
  await supabase.from("user_deadlines").delete().eq("family_unit_id", familyId);
  must("deadlines", await supabase.from("user_deadlines").insert([
    { label: "Bramblewood State application", category: "application", deadline_date: dayOffset(35), school_id: ids.schoolId("Bramblewood State University") },
    { label: "Larkspur Ridge early action application", category: "application", deadline_date: dayOffset(32), school_id: ids.schoolId("Larkspur Ridge University") },
    { label: "Submit FAFSA", category: "financial_aid", deadline_date: dayOffset(18), school_id: null },
    { label: "Cobblestone Point camp registration", category: "visit", deadline_date: dayOffset(9), school_id: ids.schoolId("Cobblestone Point University") },
    { label: "Send Copper Hollow questionnaire", category: "custom", deadline_date: dayOffset(4), school_id: ids.schoolId("Copper Hollow College") },
  ].map((d) => ({ ...d, user_id: playerId, family_unit_id: familyId }))).select("id"));
}

// Pending forwarded coach emails, pre-matched to a coach/school the way the inbound webhook does.
async function seedInboundDrafts(familyId: string, ids: Ids) {
  await supabase.from("inbound_email_drafts").delete().eq("family_unit_id", familyId);
  must("inbound drafts", await supabase.from("inbound_email_drafts").insert([
    {
      family_unit_id: familyId,
      matched_coach_id: ids.coachId("Ashgrove"), matched_school_id: ids.schoolId("Bramblewood State University"),
      sender_name: "Tom Ashgrove", sender_email: email("Tom", "Ashgrove"),
      subject: "Great to see you at the Fall Classic",
      body_text: "Jordan, our staff enjoyed watching you pitch this weekend. Your fastball command stood out. Keep us posted on your spring schedule.\n\nCoach Ashgrove",
      occurred_at: isoOffset(-1, 10),
    },
    {
      family_unit_id: familyId,
      matched_coach_id: ids.coachId("Quillfeather"), matched_school_id: ids.schoolId("Kestrel Bay University"),
      sender_name: "Ryan Quillfeather", sender_email: email("Ryan", "Quillfeather"),
      subject: "Re: Jordan Rivera - LHP, Junior",
      body_text: "Thanks for reaching out and sending the video. We're finalizing our pitching board for the class. Please send your fall showcase schedule and we'll try to get out to see you.\n\nCoach Quillfeather",
      occurred_at: isoOffset(-2, 18),
    },
  ]).select("id"));
}

async function main() {
  const parentId = await userIdFor("dana@example.com");
  const playerId = await userIdFor("jordan@example.com");
  const member = must("family", await supabase.from("family_members")
    .select("family_unit_id").eq("user_id", playerId).single());
  const familyId = member.family_unit_id as string;

  // The base seed's wipe() clears schools/coaches/interactions; this only removes its own extras first.
  const extraNames = EXTRA_SCHOOLS.map((s) => s.name);
  await supabase.from("schools").delete().eq("family_unit_id", familyId).in("name", extraNames);
  await supabase.from("coaches").delete().eq("family_unit_id", familyId).in("last_name", SECOND_COACHES.map((c) => c.last));

  const ids = await seedExtraSchoolsAndCoaches(parentId, familyId);
  await seedExtraInteractions(playerId, familyId, ids);
  await seedDeadlines(playerId, familyId, ids);
  await seedInboundDrafts(familyId, ids);
  console.log("Marketing extras seeded (11 schools, 2 pending forwarded-email drafts, 5 deadlines).");
}

main();
