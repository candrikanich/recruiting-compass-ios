import { createClient } from "@supabase/supabase-js";
import { crestDataUrl, type Crest } from "./demo-logo.ts";

// Seeds a realistic, entirely fictional family into the LOCAL Supabase stack so
// App Store screenshots show a populated app. Idempotent: reseeding wipes and
// recreates the demo family's rows.
//
// These images are public marketing: every college, coach, conference, event and logo is invented, and
// nothing shows an outcome (scholarship, commitment, coach reply) or a price. `demo-seed.test.mjs` checks it.

const SUPABASE_URL = process.env.SUPABASE_URL ?? "http://127.0.0.1:54321";
const SERVICE_ROLE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!SERVICE_ROLE_KEY) {
  console.error("SUPABASE_SERVICE_ROLE_KEY is required (`supabase status -o env`)");
  process.exit(1);
}
// The seed wipes tables with the service-role key, so require a loopback host. A substring match
// would accept e.g. https://localhost.example.com.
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

const PARENT = { email: "dana@example.com", name: "Dana Rivera", role: "parent" } as const;
const PLAYER = { email: "jordan@example.com", name: "Jordan Rivera", role: "player" } as const;
// A second guardian: with only one, Family management explains why they cannot be removed yet.
const SECOND_PARENT = { email: "alex@example.com", name: "Alex Rivera", role: "parent" } as const;
const PASSWORD = "DemoPassword1";
const BASEBALL_SPORT_ID = "d1aacf0c-4dfe-4ded-bca2-0e151c83cc25";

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

// The demo athlete is always a junior (the seeded tasks are grade 11); school years roll over in August.
const juniorGraduationYear = (): number => {
  const today = new Date();
  return today.getFullYear() + (today.getMonth() >= 7 ? 2 : 1);
};

async function ensureAuthUser(email: string, name: string, role: string): Promise<string> {
  const created = await supabase.auth.admin.createUser({
    email,
    password: PASSWORD,
    email_confirm: true,
    user_metadata: { display_name: name, role },
  });
  if (created.data.user) return created.data.user.id;

  const { data } = await supabase.auth.admin.listUsers({ page: 1, perPage: 1000 });
  const existing = data?.users.find((u) => u.email === email);
  if (!existing) {
    console.error(`Cannot create or find ${email}:`, created.error?.message);
    process.exit(1);
  }
  // A leftover account may have a different password; the capture test signs in with PASSWORD.
  must("reset demo credentials", await supabase.auth.admin.updateUserById(existing.id, {
    password: PASSWORD,
    email_confirm: true,
    user_metadata: { display_name: name, role },
  }));
  return existing.id;
}

async function upsertUserRow(id: string, email: string, name: string, role: string, extra: object = {}) {
  must("users upsert", await supabase
    .from("users")
    .upsert({ id, email, full_name: name, role, onboarding_completed: true, ...extra }, { onConflict: "id" })
    .select("id"));
}

async function ensureFamily(parentId: string, playerId: string): Promise<string> {
  const { data: member } = await supabase
    .from("family_members").select("family_unit_id").eq("user_id", parentId).maybeSingle();
  let familyId = member?.family_unit_id as string | undefined;

  if (!familyId) {
    const unit = must("family_units", await supabase
      // inbound_token is NOT NULL (^[a-z0-9]{8}$); a fixed token keeps the forwarding address stable on camera.
      .from("family_units").insert({ family_name: "Rivera Family", created_by_user_id: parentId, inbound_token: "rvra2026", family_code: "FAM-DEMO27", code_generated_at: isoOffset(-40) })
      .select("id").single());
    familyId = unit.id as string;
    must("parent member", await supabase.from("family_members")
      .insert({ family_unit_id: familyId, user_id: parentId, role: "parent" }).select("id"));
  }

  // Checked separately: the parent may already belong to a family that lacks the player.
  const { data: playerMember } = await supabase
    .from("family_members").select("id").eq("user_id", playerId).eq("family_unit_id", familyId).maybeSingle();
  if (!playerMember) {
    must("player member", await supabase.from("family_members")
      .insert({ family_unit_id: familyId, user_id: playerId, role: "player" }).select("id"));
  }

  const { data: profile } = await supabase
    .from("player_profiles").select("id").eq("user_id", playerId).maybeSingle();
  if (!profile) {
    must("player_profile", await supabase.from("player_profiles").insert({
      user_id: playerId,
      family_unit_id: familyId,
      hash_slug: "jrdn26",
      bio: "Left-handed pitcher and outfielder. Team captain, honor roll.",
      looking_for: "D1 and D3 programs with strong academics and a development-first culture.",
    }).select("id"));
  }
  return familyId;
}

async function wipe(parentId: string, playerId: string) {
  await supabase.from("interactions").delete().in("logged_by", [parentId, playerId]);
  await supabase.from("performance_metrics").delete().eq("user_id", playerId);
  // Nothing seeds this table; the delete clears rows left by earlier versions of this seed.
  await supabase.from("offers").delete().eq("user_id", playerId);
  await supabase.from("events").delete().eq("user_id", playerId);
  await supabase.from("notifications").delete().in("user_id", [parentId, playerId]);
  await supabase.from("coaches").delete().eq("user_id", parentId);
  await supabase.from("schools").delete().eq("user_id", parentId);
}

type SchoolSeed = {
  name: string; city: string; state: string; division: string; conference: string;
  status: string; fit_tier: string; is_favorite?: boolean; website: string;
  crest: Crest; colour: string;
  // Open country or a town without a campus: School Detail renders an Apple Maps snapshot here.
  latitude: number; longitude: number; enrollment: number; admissionRate: number;
  coach: { first: string; last: string; role: "head" | "recruiting"; };
};

const SCHOOLS: SchoolSeed[] = [
  { name: "Larkspur Ridge University", city: "Lake Lure", state: "NC", division: "D1", conference: "Blue Heron", status: "contacted", fit_tier: "reach", is_favorite: true, website: "https://larkspurridge.example", crest: "chevron", colour: "#1f4e79", latitude: 35.4279, longitude: -82.2049, enrollment: 6200, admissionRate: 0.38, coach: { first: "Marcus", last: "Thornquist", role: "head" } },
  { name: "Copper Hollow College", city: "Townsend", state: "TN", division: "D1", conference: "Blue Heron", status: "interested", fit_tier: "match", is_favorite: true, website: "https://copperhollow.example", crest: "diamond", colour: "#9c4a1a", latitude: 35.6762, longitude: -83.7557, enrollment: 2900, admissionRate: 0.52, coach: { first: "Eric", last: "Vandermolen", role: "recruiting" } },
  { name: "Bramblewood State University", city: "Floyd", state: "VA", division: "D1", conference: "Lantern", status: "contacted", fit_tier: "match", website: "https://bramblewoodstate.example", crest: "stripes", colour: "#5b2a6e", latitude: 36.9112, longitude: -80.3198, enrollment: 11800, admissionRate: 0.71, coach: { first: "Tom", last: "Ashgrove", role: "head" } },
  { name: "Kestrel Bay University", city: "Apalachicola", state: "FL", division: "D1", conference: "Lantern", status: "contacted", fit_tier: "match", website: "https://kestrelbay.example", crest: "ring", colour: "#0f6b6b", latitude: 29.7258, longitude: -84.9857, enrollment: 8400, admissionRate: 0.64, coach: { first: "Ryan", last: "Quillfeather", role: "recruiting" } },
  { name: "Thistledown College", city: "Madison", state: "GA", division: "D1", conference: "Copperleaf", status: "researching", fit_tier: "match", website: "https://thistledown.example", crest: "chevron", colour: "#7a1f2b", latitude: 33.5957, longitude: -83.4679, enrollment: 3600, admissionRate: 0.47, coach: { first: "Kevin", last: "Marrowby", role: "head" } },
  { name: "Juniper Flats University", city: "Saluda", state: "NC", division: "D1", conference: "Copperleaf", status: "researching", fit_tier: "safety", website: "https://juniperflats.example", crest: "stripes", colour: "#2e6b34", latitude: 35.2376, longitude: -82.3473, enrollment: 5100, admissionRate: 0.82, coach: { first: "Paul", last: "Ostergaard", role: "head" } },
  { name: "Foxglove College", city: "Jonesborough", state: "TN", division: "D3", conference: "Lantern", status: "contacted", fit_tier: "safety", website: "https://foxglove.example", crest: "diamond", colour: "#8a2d6b", latitude: 36.2943, longitude: -82.4735, enrollment: 1700, admissionRate: 0.58, coach: { first: "Greg", last: "Fenwhistle", role: "head" } },
  { name: "Saltmarsh Valley University", city: "Fairhope", state: "AL", division: "D1", conference: "Blue Heron", status: "researching", fit_tier: "match", website: "https://saltmarshvalley.example", crest: "ring", colour: "#33475b", latitude: 30.5230, longitude: -87.9033, enrollment: 9300, admissionRate: 0.69, coach: { first: "Sam", last: "Brightwater", role: "recruiting" } },
];

// What "Lookup college data" would store in schools.academic_info, with invented numbers and no prices.
const academicInfo = (s: SchoolSeed) => ({
  address: "100 Orchard Road", city: s.city, state: s.state,
  latitude: s.latitude, longitude: s.longitude,
  student_size: s.enrollment, admission_rate: s.admissionRate,
  sat_25th: 1180, sat_75th: 1390, act_25th: 25, act_75th: 31,
});

// The family's own research notes, so School Detail shows filled Pros/Cons and Why sections.
type FamilyNotes = { pros: string[]; cons: string[]; why_program: string; fit_reason: string };
const FAMILY_NOTES: Record<string, FamilyNotes> = {
  "Larkspur Ridge University": {
    pros: ["Strong academics", "Small class sizes", "Pitching development"],
    cons: ["Competitive admissions", "Deep pitching roster"],
    why_program: "Good balance of classes and baseball, and the staff publishes its development plan.",
    fit_reason: "Top of the list for academics. Planning an unofficial visit this spring.",
  },
  "Copper Hollow College": {
    pros: ["Close to home", "Small campus"],
    cons: ["Limited engineering majors"],
    why_program: "A close-knit program a few hours from home.",
    fit_reason: "Watch their spring schedule and send new video.",
  },
  "Bramblewood State University": {
    pros: ["Lots of majors", "Lantern schedule"],
    cons: ["Large campus"],
    why_program: "Great balance of academics and baseball.",
    fit_reason: "Sending highlight video after the winter season.",
  },
  "Kestrel Bay University": {
    pros: ["Warm weather", "Smaller classes"],
    cons: ["Long drive"],
    why_program: "Strong marine science program and year-round practice.",
    fit_reason: "Emailed the recruiting coordinator; following up next week.",
  },
  "Thistledown College": {
    pros: ["Excellent academics", "Small campus"],
    cons: ["Long travel from Charlotte"],
    why_program: "Top academics and a small, close-knit program.",
    fit_reason: "Still researching; adding to the spring showcase list.",
  },
  "Juniper Flats University": {
    pros: ["Close to home", "Small classes", "Room on the pitching staff"],
    cons: ["Smaller baseball program"],
    why_program: "Local school with a great reputation and a real path to playing time.",
    fit_reason: "A strong safety option with good academics.",
  },
  "Foxglove College": {
    pros: ["Top academics", "Friendly town"],
    cons: ["D3: no athletic aid"],
    why_program: "Strong pre-med path; Jordan is interested in the sports medicine program.",
    fit_reason: "Emailed the head coach about roster needs.",
  },
  "Saltmarsh Valley University": {
    pros: ["Great location", "Competitive schedule"],
    cons: ["Far from home"],
    why_program: "Fun campus and a competitive baseball program.",
    fit_reason: "Just getting started; need to fill out the questionnaire.",
  },
};

async function seedSchoolsAndCoaches(parentId: string, familyId: string) {
  const rows = SCHOOLS.map((school) => {
    const { coach: _coach, crest, colour, latitude: _lat, longitude: _lon, enrollment: _size, admissionRate: _rate, ...s } = school;
    return {
      ...s, user_id: parentId, family_unit_id: familyId, location: `${s.city}, ${s.state}`,
      favicon_url: crestDataUrl(crest, colour), academic_info: academicInfo(school), ...FAMILY_NOTES[s.name],
    };
  });
  const schools = must("schools", await supabase.from("schools").insert(rows).select("id, name"));
  const schoolId = (name: string) => schools.find((s) => s.name === name)!.id as string;

  const coaches = must("coaches", await supabase.from("coaches").insert(
    SCHOOLS.map((s) => ({
      school_id: schoolId(s.name),
      user_id: parentId,
      family_unit_id: familyId,
      role: s.coach.role,
      first_name: s.coach.first,
      last_name: s.coach.last,
      email: `${s.coach.first.toLowerCase()}.${s.coach.last.toLowerCase()}@example.edu`,
      last_contact_date: dayOffset(-3),
    }))
  ).select("id, first_name, last_name, school_id"));
  return { schoolId, coachFor: (name: string) => coaches.find((c) => c.school_id === schoolId(name))!.id as string };
}

async function seedInteractions(
  loggedById: string, familyId: string,
  ids: Awaited<ReturnType<typeof seedSchoolsAndCoaches>>
) {
  // Outbound only: an inbound row would read as a coach's reply, which store images must not promise.
  const rows = [
    ["Larkspur Ridge University", "email", "outbound", "Spring schedule and new video", "Sent the spring schedule and a new bullpen video.", "positive", -2],
    ["Larkspur Ridge University", "phone_call", "outbound", "Called the baseball office", "Asked about camp dates and how to send updated grades.", "neutral", -9],
    ["Larkspur Ridge University", "email", "outbound", "Intro email and highlight video", "Introduced myself and linked my skills video.", "neutral", -30],
    ["Copper Hollow College", "email", "outbound", "Questionnaire submitted", "Filled out the recruiting questionnaire.", "positive", -6],
    ["Bramblewood State University", "email", "outbound", "Interest in Bramblewood State baseball", "Sent my transcript and winter schedule.", "neutral", -14],
    ["Kestrel Bay University", "dm", "outbound", "DM to Coach Quillfeather", "Introduced myself and linked film.", "neutral", -11],
    ["Foxglove College", "email", "outbound", "Interest in Foxglove baseball", "Asked about academic fit and roster needs.", "neutral", -20],
  ] as const;
  must("interactions", await supabase.from("interactions").insert(
    rows.map(([school, type, direction, subject, content, sentiment, days]) => ({
      school_id: ids.schoolId(school),
      coach_id: ids.coachFor(school),
      type, direction, subject, content, sentiment,
      occurred_at: isoOffset(days),
      logged_by: loggedById,
      family_unit_id: familyId,
    }))
  ).select("id"));
}

async function seedAthleteData(playerId: string, familyId: string, ids: Awaited<ReturnType<typeof seedSchoolsAndCoaches>>) {
  const own = { user_id: playerId, family_unit_id: familyId };

  const events = must("events", await supabase.from("events").insert([
    { ...own, name: "Meadowlark Winter Showcase", type: "showcase", city: "Mooresville", state: "NC", location: "Mooresville, NC", start_date: dayOffset(21), end_date: dayOffset(24), registered: true, attended: false },
    { ...own, name: "Larkspur Ridge Prospect Camp", type: "camp", school_id: ids.schoolId("Larkspur Ridge University"), city: "Lake Lure", state: "NC", location: "Lake Lure, NC", start_date: dayOffset(45), registered: true, attended: false },
    { ...own, name: "Copper Hollow Unofficial Visit", type: "unofficial_visit", school_id: ids.schoolId("Copper Hollow College"), city: "Townsend", state: "TN", location: "Townsend, TN", start_date: dayOffset(12), registered: true, attended: false },
  ]).select("id, name"));

  const showcaseId = events.find((e) => e.name === "Meadowlark Winter Showcase")!.id as string;
  const metric = (metric_type: string, value: number, unit: string, days: number, event_id: string | null = null) =>
    ({ ...own, metric_type, value, unit, recorded_date: dayOffset(days), verified: false, source: "Self-reported", event_id });
  must("metrics", await supabase.from("performance_metrics").insert([
    metric("velocity", 78.0, "mph", -180), metric("velocity", 79.5, "mph", -120),
    metric("velocity", 81.0, "mph", -60), metric("velocity", 82.5, "mph", -20),
    metric("exit_velo", 81.0, "mph", -150), metric("exit_velo", 83.0, "mph", -90), metric("exit_velo", 86.0, "mph", -25),
    metric("sixty_time", 7.4, "sec", -150), metric("sixty_time", 7.2, "sec", -70), metric("sixty_time", 7.1, "sec", -25),
  ]).select("id"));
}

async function seedNotifications(userId: string) {
  must("notifications", await supabase.from("notifications").insert([
    { user_id: userId, type: "follow_up_reminder", title: "Follow up with Larkspur Ridge", message: "It's been 9 days since you called. Send Coach Thornquist an update.", priority: "normal", scheduled_for: isoOffset(0) },
    { user_id: userId, type: "deadline_alert", title: "Prospect camp in 45 days", message: "Check what to bring to the Larkspur Ridge camp.", priority: "normal", scheduled_for: isoOffset(1) },
  ]).select("id"));
}

// Home recommends real colleges from the NCAA catalog. The web API only recommends schools that sponsor the
// athlete's sport once any program data exists, so one made-up program leaves nothing to recommend.
async function hideRealRecommendations() {
  must("college_programs", await supabase.from("college_programs").upsert(
    { school_catalog_key: "larkspur ridge university", sport: "Baseball", division: "D1", gender: "men" },
    { onConflict: "school_catalog_key,sport,gender" },
  ).select("id"));
}

// The app gates players on a `player` preferences row with a primary sport.
async function seedPlayerPreferences(playerId: string) {
  await supabase.from("user_preferences").delete().eq("user_id", playerId).eq("category", "player");
  must("user_preferences", await supabase.from("user_preferences").insert({
    user_id: playerId,
    category: "player",
    data: {
      graduation_year: juniorGraduationYear(),
      high_school: "Hollow Creek High School",
      club_team: "Meadowlarks 17U",
      primary_sport: "Baseball",
      primary_position: "LHP",
      height_inches: 74,
      weight_lbs: 185,
      gpa: 3.9,
      sat_score: 1420,
      act_score: 34,
      school_state: "NC",
      campus_size_preference: "medium",
      cost_sensitivity: "medium",
      gender: "male",
    },
  }).select("id"));

  // Home location powers distance labels, the distance filter and the map's "Distance from Home".
  await supabase.from("user_preferences").delete().eq("user_id", playerId).eq("category", "location");
  must("home location", await supabase.from("user_preferences").insert({
    user_id: playerId,
    category: "location",
    data: { city: "Charlotte", state: "NC", zip: "28277", latitude: 35.0527, longitude: -80.8431 },
  }).select("id"));
}

// Timeline "status" scores completed required tasks for the athlete's grade level.
async function seedTasks(playerId: string) {
  await supabase.from("athlete_task").delete().eq("athlete_id", playerId);
  const tasks = must("tasks", await supabase.from("task").select("id, required").eq("grade_level", 11));
  const required = tasks.filter((t) => t.required).map((t) => t.id as string);
  const done = required.slice(0, 9).map((task_id) => ({
    athlete_id: playerId, task_id, status: "completed", completed_at: isoOffset(-14),
  }));
  const inProgress = required.slice(9, 11).map((task_id) => ({ athlete_id: playerId, task_id, status: "in_progress" }));
  must("athlete_task", await supabase.from("athlete_task").insert([...done, ...inProgress]).select("id"));
}

async function main() {
  const parentId = await ensureAuthUser(PARENT.email, PARENT.name, PARENT.role);
  const playerId = await ensureAuthUser(PLAYER.email, PLAYER.name, PLAYER.role);
  const secondParentId = await ensureAuthUser(SECOND_PARENT.email, SECOND_PARENT.name, SECOND_PARENT.role);
  await upsertUserRow(parentId, PARENT.email, PARENT.name, PARENT.role);
  await upsertUserRow(secondParentId, SECOND_PARENT.email, SECOND_PARENT.name, SECOND_PARENT.role);
  await upsertUserRow(playerId, PLAYER.email, PLAYER.name, PLAYER.role, {
    graduation_year: juniorGraduationYear(),
    primary_sport_id: BASEBALL_SPORT_ID,
    primary_position_custom: "LHP / OF",
    gpa: 3.9, high_school: "Hollow Creek High School", club_team: "Meadowlarks 17U",
    hometown_city: "Charlotte", hometown_state: "NC", height_inches: 74, weight_lbs: 185,
    jersey_number: "22", dominant_side: "left", profile_completeness: 92,
    phase_milestone_data: { onboarding_complete: true },
    // A finished first-run checklist, so Home shows real tasks instead of setup steps.
    nux_progress: {
      version: 1, checklist: { items: {}, dismissedAt: isoOffset(-30), allCompleteAt: null },
      firstVisits: {}, dismissals: {},
    },
    // Explicit: web's get_athlete_status maps a null phase to grade 12, which would score the
    // seeded grade-11 tasks against the senior-year denominator.
    current_phase: "junior",
    date_of_birth: `${juniorGraduationYear() - 18}-03-15`,
  });
  const familyId = await ensureFamily(parentId, playerId);

  const { data: secondMember } = await supabase
    .from("family_members").select("id").eq("user_id", secondParentId).maybeSingle();
  if (!secondMember) {
    must("second parent member", await supabase.from("family_members")
      .insert({ family_unit_id: familyId, user_id: secondParentId, role: "parent" }).select("id"));
  }
  await hideRealRecommendations();
  await seedPlayerPreferences(playerId);
  await wipe(parentId, playerId);
  const ids = await seedSchoolsAndCoaches(parentId, familyId);
  await seedInteractions(playerId, familyId, ids);
  await seedAthleteData(playerId, familyId, ids);
  await seedNotifications(playerId);
  await seedTasks(playerId);

  console.log(`Demo seed complete. Login: ${PLAYER.email} / ${PASSWORD}`);
}

main();
