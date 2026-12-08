# Changelog

## 0.3.6 — Search Reliability & Automatic Recovery
- Hourly recruitment task is enabled and has populated live data. Initial verification: 103 companies, 159 sources, 239 source-country targets, 417 source checks, 14 persisted vacancies and 25 run records; 24 partial and one stale running batch.
- Added run heartbeat, unique active batch guard, terminal-run protection and actual imported-count reconciliation. New owner-only security-invoker health view and automatic five-minute recovery after two hours of inactivity. Partial coverage and actual failures/recovery produce distinct alerts.
- Recovered the old running batch with three committed vacancies and no recorded source checks. All 14 vacancies preserved; screening totals marked incomplete. Recovery and 3-vacancy batch alerts accepted by both registered device services.
- Rollback tests: one-running-run constraint, heartbeat, reconciliation, terminal rejection, partial alert classification, no recovery of fresh batch, anon denial. No persistent test records or consumed vacancy IDs.
- Updated real dashboard and search monitor with persisted imports, checks, last activity, recovery status, incomplete totals and finished search history. Existing auth, review, directory, notifications and PWA retained. JS syntax checked; live browser acceptance and next scheduled run with new safeguards pending. No paid service.

## 0.3.5 — permanent change-event automation (backend only, 2026-12-06)
- Corrected premature release alert: GitHub Pages deployment run 80 succeeded and the live public manifest returned V0.3.5; publication alert accepted by both registered push services. Private scheduled release watcher checks future public manifest and dashboard agreement and deduplicates release alerts.
- Added immediate notification-insert dispatch wakeup, durable minute fallback, automatic GitHub main-branch commit monitor with paginated checkpoint/catch-up and migration-ledger monitor. First actual schema migration and Git commit events were automatically recorded and accepted by both devices, without manual alert creation.
- Added authenticated GitHub Actions push-event receiver, restricted to signed OIDC tokens for the exact repository ID, main branch and named workflow. GitHub workflow submits commit event; polling fallback uses the same dedupe key. No repository secrets or paid service required. Direct workflow delivery is pending first-run verification.
- New automatic events generate separate persistent alerts; the existing website version remains 0.3.5 because this correction changes backend automation, not the frontend. No claim of instant delivery or monitoring every internal event; user device display and next actual new-version monitor path still require verification.

## 0.3.5 — Automatic development and update notifications
- Added per-notification/device delivery outbox, service-only claim RPC, secret-protected Edge Function and conditional one-minute pg_cron dispatch using pg_net. New website notifications automatically enqueue for registered devices; manual push tests excluded to avoid double sends. Max four attempts, backoff and notification tags; push service acceptance is not proof of device display. No private vacancy details on lock screen.
- Backfilled the five V0.3.4 development alerts; first live server dispatch returned HTTP 200 with 10/10 accepted, zero failures or write errors. Device receipt still to be confirmed. Existing service worker retained with new event-specific titles and stable notification tags. Older workers may display generic titles until updated.
- Every completed development stage and each release gets a saved system alert; explicit release announcement is part of the release procedure. Publication can lag the Git commit. Automatic search execution remains unconnected. No paid service activated; existing free-tier usage limits apply.

## 0.3.4 — Comprehensive search foundation
- Additive company directory, source registry and country-specific audit tables with owner-only SELECT, service-only writes; security-invoker due queue. Seeded 16 discovered sources and 11 employers, 61 source-country targets; all unchecked. Official links identified through public research; no private user information committed.
- Service-only verified-vacancy importer validates active/eligible candidate, verification freshness, deadline and active run; serializes trusted import calls, matches exact canonical URL / employer reference / dedupe key and linked sources, holds ambiguous company/title/location matches. Rolled-back tests confirmed import, duplicate link, ambiguous hold, counter preservation and blocked browser import/anonymous registry read.
- Company Directory and Source Coverage interface use live database, filter by country/outcome, show due queue and real checked counts. Existing workspace/auth/PWA preserved. JS syntax checked; live browser testing pending. Initial default 24-hour successful-check interval and 6-hour unsuccessful retry; not yet scheduled.
- New system notification per completed development stage. No test or real vacancies imported in this foundation release; automated execution and device push for vacancy alerts remain pending.

## 0.3.3 — iPhone and PWA icon compatibility hotfix
- User acceptance testing (2026-12-06): all four manual notification checks passed — iPhone receipt, Windows desktop receipt, receipt with website closed, and clicking the notification opens GCC Career Hub. User-confirmed results; automated vacancy-triggered push and retry/deduplication remain pending.
- Rasterized the existing gold helmet SVG to opaque PNG icons (180, 192 and 512 pixels); verified Git blob hashes match the generated PNGs.
- Dedicated 180px apple-touch-icon on dashboard, login and recovery pages; 192/512 PNGs in manifest and PNG notification icon. Existing SVG retained. No auth, database or delivery logic changed.
- Three-part version number retained for existing update detection; later milestones renumbered. iOS Home Screen icon rendering requires user verification; reinstall may be necessary.

## 0.3.2 — PWA and manual device push test
- Manifest, SVG helmet icon, scoped network-only service worker (no private data cached), notification click handling and explicit device opt-in/disable/test controls in existing notification centre. iPhone Home Screen installation required for Web Push.
- Additive push migration: private keypair and service-only device/limit tables. Deployed careerhub-push Edge Function V1; validates user JWT and owner authorization inside handler, allowlists vendor HTTPS endpoints, disallows redirects, uses pinned npm libraries, returns only public VAPID key. Private key generated server-side on first key request. Generic notification content and one-minute test rate limit, ten-device cap. Delivery acceptance is not proof of receipt.
- SQL tests passed: rate limit, authenticated/anonymous device denial and authenticated key/limit RPC denial; rolled back. No registered devices or generated keys at test time. RLS-without-policy advisor notices intentional for service-only tables; existing leaked-password warning unchanged.
- Frontend JavaScript syntax checked; deployment and actual authenticated Edge Function runtime, registration, browser install and push reception not yet verified. SVG icon rendering on iPhone not verified. Explicit logout attempts device revocation; cross-device logout/revocation not fully tested. No scheduled delivery yet, no paid service.

## 0.3.1 — live dashboard and four-level navigation
- Replaced test-only frontend with real authorized vacancy/search-run data; original test table retained. New modular workspace-v031.js and workspace-v031.css. Existing notification centre, authentication, logout, password recovery and version polling preserved.
- Default dashboard, frozen welcome-back briefing, real import/country counts, pending/backlog queue, completed run history, Ali AI activity report, recorded deadlines within seven days, Resume Work. No fake data or inferred schedule. Missing/failed reads labeled.
- Collapsible four-level sidebar for all six categories, full-row toggle, country names only, nonzero country branches, job titles, counts, hover white, breadcrumbs, table/card views, ID search, full details, explicit status save, basic My Applications list, notification batch deep link. Future modules reserved.
- Applied additive careerhub_v031_activity_briefing migration, atomic security-invoker activity function and 30-minute inactivity interval. SQL owner/unauthorized access and stable briefing tests passed; rollback. JS syntax and ten queue/briefing/batch predicate tests passed. Live browser/deployment and authenticated API integration remain to verify.
- Expired queue strictly expired + not_applied; closed not inferred expired, applied jobs remain in My Applications, history retained. No paid service activated.
- Unattended importer, device push, scoring, follow-up/interview tracking and full productivity history pending.

## Website 0.2.6 — notification foundation (database 0.3.0 retained)
- Added notification bell, exact unread count, paginated history, individual/mark-all read actions, 60-second visible-page refresh, and linked import-batch/search details. Header now uses Ali AI.
- Applied careerhub_notification_foundation migration; notifications are owner-only under RLS, client updates limited to read_at. Vacancy import_run_id links actual batch rows; terminal search-run trigger generates one vacancy alert per run when linked imports exist and separate error alert for failures/mismatches.
- SQL tests passed: one linked-batch alert, repeated-run update deduplication, zero-import silence, failure alert, authorized read/mark-read, forbidden content edit, unauthorized and anonymous denial. Rolled back all tests; vacancy IDs/counters unchanged. Existing password-protection advisor warning remains.
- Website JavaScript syntax checked; publication and live browser tests not yet confirmed. No PWA, native laptop/iPhone push, notification preferences or unattended importer yet. Existing scheduled ChatGPT alerts unchanged until end-to-end delivery verified.
- No paid service activated. Database migration snapshot: database/notification-foundation.sql.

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
