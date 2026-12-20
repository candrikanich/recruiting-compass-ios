-- Supabase advisor fixes: function EXECUTE grants, search_path, FK indexes
--
-- DRAFT for review. Not applied anywhere. Migrations live in the web repo;
-- copy this into its supabase/migrations/ when approved, test on
-- recruiting-compass-qa first.
--
-- Source: Supabase security + performance advisors on recruiting-compass-prod,
-- 2026-12-20. Every function below was checked against pg_policies, pg_trigger
-- and other function bodies before deciding whether to revoke.
--
-- Background: Postgres grants EXECUTE on new functions to PUBLIC, and Supabase
-- also grants it to anon/authenticated, so every public-schema function is
-- callable at /rest/v1/rpc/<name>. Revoking EXECUTE from a trigger function
-- does NOT stop the trigger firing: the privilege is checked only at
-- CREATE TRIGGER time, never when the trigger runs.
--
-- Expand-then-contract: nothing here removes a column, endpoint or response
-- field; old iOS versions are unaffected.

begin;

-- ---------------------------------------------------------------------------
-- 1. Trigger functions exposed as RPC endpoints
--    None of these can be called usefully over the API (Postgres refuses to
--    call a trigger function outside a trigger), but they are listed as RPCs
--    and SECURITY DEFINER ones show up in the advisor. Close them entirely.
-- ---------------------------------------------------------------------------
revoke execute on function public.advance_school_status_on_interaction() from public, anon, authenticated;
revoke execute on function public.document_share_tokens_guard()          from public, anon, authenticated;
revoke execute on function public.invalidate_public_profile_snapshot()   from public, anon, authenticated;
revoke execute on function public.notify_on_inbound_interaction()        from public, anon, authenticated;
revoke execute on function public.notify_on_offer()                      from public, anon, authenticated;
revoke execute on function public.stamp_coach_last_contact()             from public, anon, authenticated;
revoke execute on function public.derive_family_unit_id()                from public, anon, authenticated;
-- SECURITY INVOKER triggers, same tidy-up:
revoke execute on function public.enforce_minimum_age()                  from public, anon, authenticated;
revoke execute on function public.video_links_enforce_max5()             from public, anon, authenticated;
revoke execute on function public.video_links_set_updated_at()           from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Helpers signed-out users have no reason to call
-- ---------------------------------------------------------------------------
-- Called only by guard_users_privileged_columns (a SECURITY INVOKER trigger on
-- users, so signed-in callers still need EXECUTE). Signed-out users can't write
-- to users, so anon never needs it.
revoke execute on function public._caller_has_parent_in_family() from public, anon;
grant  execute on function public._caller_has_parent_in_family() to authenticated;

-- iOS calls this signed in only (PerformanceServiceImpl). It's SECURITY INVOKER, so
-- RLS already protects it; this just removes it from the signed-out API.
revoke execute on function public.set_primary_metric(uuid) from public, anon;
grant  execute on function public.set_primary_metric(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Deliberately LEFT callable by anon (flagged by the advisor, but intended):
--   get_ios_version_policy, get_ios_disabled_features
--       -> the app checks these before sign-in (force-update / kill switch)
--   get_family_invitation_by_token, get_guardian_claim_by_token
--       -> invite and claim links open before the person has an account;
--          token-gated
--   profile_visible_to_public, can_access_family_player_prefs
--       -> used in RLS policies on role `public` (player_profiles,
--          user_preferences, athlete_task). Postgres evaluates every
--          permissive policy, so revoking from anon would make signed-out
--          reads of public profiles fail with "permission denied" instead of
--          filtering rows.
-- The 40 "authenticated can execute SECURITY DEFINER" findings are the app's
-- real RPCs and RLS helpers; leave them.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 3. Pin search_path on the 4 functions with a mutable one
--    set_primary_metric names performance_metrics without a schema, so use
--    `public, pg_temp` (same as most existing functions here) rather than ''.
-- ---------------------------------------------------------------------------
alter function public.enforce_minimum_age()         set search_path = public, pg_temp;
alter function public.video_links_enforce_max5()    set search_path = public, pg_temp;
alter function public.video_links_set_updated_at()  set search_path = public, pg_temp;
alter function public.set_primary_metric(uuid)      set search_path = public, pg_temp;

-- ---------------------------------------------------------------------------
-- 4. Index the 4 unindexed foreign keys
--    Tables are tiny today, so a plain CREATE INDEX inside the transaction is
--    fine (no CONCURRENTLY needed).
-- ---------------------------------------------------------------------------
create index if not exists document_share_tokens_created_by_idx
  on public.document_share_tokens (created_by);
create index if not exists documents_inherited_objects_family_unit_id_idx
  on public.documents_inherited_objects (family_unit_id);
create index if not exists revenuecat_events_billing_account_id_idx
  on public.revenuecat_events (billing_account_id);
create index if not exists school_logo_overrides_created_by_idx
  on public.school_logo_overrides (created_by);

commit;

-- ---------------------------------------------------------------------------
-- Verify after applying (expect: anon_x/auth_x false for section 1,
-- anon_x false + auth_x true for section 2, search_path set for section 3)
-- ---------------------------------------------------------------------------
-- select p.proname,
--        has_function_privilege('anon', p.oid, 'EXECUTE')          as anon_x,
--        has_function_privilege('authenticated', p.oid, 'EXECUTE') as auth_x,
--        p.proconfig
-- from pg_proc p join pg_namespace n on n.oid = p.pronamespace
-- where n.nspname = 'public'
--   and p.proname in ('advance_school_status_on_interaction','document_share_tokens_guard',
--     'invalidate_public_profile_snapshot','notify_on_inbound_interaction','notify_on_offer',
--     'stamp_coach_last_contact','derive_family_unit_id','enforce_minimum_age',
--     'video_links_enforce_max5','video_links_set_updated_at',
--     '_caller_has_parent_in_family','set_primary_metric')
-- order by 1;
--
-- Smoke test on QA: add an interaction (fires 3 triggers), add an offer,
-- add a video link, set a primary metric, open a public profile signed out.
--
-- Rollback (if anything misbehaves):
--   grant execute on function public.<name>(<args>) to public, anon, authenticated;
--   alter function public.<name>(<args>) reset search_path;
--   drop index if exists public.<index_name>;
