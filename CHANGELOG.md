# Changelog

## 0.3.0 — 2026-12-06 — database foundation
- Applied additive migration `careerhub_v030_vacancy_foundation`; SQL snapshot in database/v0.3.0-foundation.sql.
- Added vacancies, vacancy_sources, job_search_runs, workspace_activity and private country counters.
- Kept original connection_test table, auth, policies and website unchanged; frontend remains 0.2.5 until dashboard release.
- Verified service-role inserts with six independent first IDs and second KWI ID; duplicate canonical URL rejected without consuming counter on failed insert; authorized read/review update, forbidden title edit, activity insertion, unauthorized read/update denial and anonymous read denial.
- All test writes rolled back; 0 permanent vacancies, all 6 counters 0, original 1 connection-test row intact.
- Security advisor: existing leaked-password-protection-disabled warning only. No claim of full security audit.
- Scheduled imports and dashboard connection not implemented in this milestone.
- Canonical URL and employer-reference constraints are foundation, not comprehensive cross-platform deduplication.

## 0.2.5 — website
- Persistent browser session and automatic published-version detection.
- User confirmed browser restart test.
- Server session limits and update notification end-to-end test remain to verify.

## 0.2.4
- Matching gold helmet in dashboard header.

## 0.2.3
- Recovery redirect handling; user confirmed recovery working.
