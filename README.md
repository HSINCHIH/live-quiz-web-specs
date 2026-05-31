# Live Quiz Web — Specification Documents

> These are the actual working specification documents used to build **Live Quiz Web**,
> a real-time quiz game system designed for events like company year-end parties and weddings.
>
> Written in Traditional Chinese (the author's working language), shared as-is to reflect
> real-world SDD (Specification-Driven Development) practice.

---

## What is Live Quiz Web?

A zero-install, real-time quiz game for live events.

Guests scan a QR Code on screen, enter a nickname, and instantly join from their phones —
no app download required. The host controls question flow from a dashboard;
all player screens sync within 500ms via WebSocket.

**Tech stack:** Flutter Web · Supabase (PostgreSQL + Realtime + Auth) · Cloudflare Pages

---

## Document Index

### 1. `initial_schema.sql` — PostgreSQL / Supabase DB Schema

The complete database schema executed on Supabase at project init.

Key design decisions worth noting:

- **`question_answers` is a separate table** with no SELECT policy for players —
  this is how correct answers are kept hidden until the host reveals them,
  even if a player opens browser DevTools.
- **Scoring is server-side only** — calculated inside a PostgreSQL trigger
  (`trg_score_answer`) on `answers` INSERT, using `question_started_at` for
  time-bonus calculation. Players cannot manipulate scores from the client.
- **Anonymous Auth via Supabase** — players get a real JWT via
  `signInAnonymously()`, stored in the browser. RLS policies use `auth.uid()`
  to isolate each player's data. Reconnection after page refresh works
  automatically because the token persists in localStorage.
- **pg_cron for license management** — two daily cron jobs automatically
  ban expired host accounts and unban newly activated ones, removing the need
  for manual admin intervention.

Tables: `host_accounts` · `rooms` · `questions` · `question_options` ·
`question_answers` · `players` · `answers`

---

### 2. `Live_Quiz_Web.md` — Technical Specification (Dev Spec)

The primary spec handed to GitHub Copilot for code generation.

Covers:

| Section | Contents |
|---|---|
| Roles & User Flows | Super Admin / Host / Player journeys with exact routing |
| Auth & Security | JWT role claims, Edge Function patterns, service_role key isolation |
| Realtime Architecture | WebSocket sync strategy, which tables publish to Realtime |
| RLS Policies | Full policy definitions per table per role |
| Scoring Logic | Base 1000pts + up to 500pt time bonus, trigger implementation |
| Edge Functions | `manage-host` function spec for Admin API operations |
| State Machine | Room status transitions (`waiting` → `playing` → `ended`) |
| Data Cleanup | pg_cron schedule for purging old session data |

---

### 3. `spec_user.md` — User-Facing Product Document

A non-technical document written for business owners and event organizers
evaluating the product.

Explains the system from the perspective of each role:

- **Super Admin** — account provisioning, renewal, quota management
- **Host (customer)** — pre-event setup, live game control flow
- **Player (guest)** — the 30-second onboarding experience, reconnection behavior

Also includes the scoring table, supported question formats (text / image / mixed),
system limits (≤100 concurrent players), and an FAQ section covering common
edge cases (mid-game disconnection, duplicate nicknames, post-event data retention).

---

### 4. `UI_Design_Plan.md` — UI & Design Token Specification

The visual design specification used to guide AI-generated Flutter UI code.
Based on the **Figma Marketing Design System** token rules.

Key rules defined:

| Area | Rule |
|---|---|
| Color Semantics | 11 named color blocks mapped to specific UI states (e.g. `block-navy` for game-end ceremony, `block-lime` for correct answer) |
| Typography | `figmaSans` (Inter Variable) for body/headings; `figmaMono` (JetBrains Mono) for eyebrow labels and captions only |
| Buttons | Pill shape (`border-radius: 50px`); one `button-primary` (black/white) per viewport max |
| Layout | Color blocks always separated by white canvas with `spacing.section = 96px` |
| Status Chips | Pill + `typography.caption` + semantic color per room/account state |

Contains full page-by-page specs for all 12+ screens:
Super Admin dashboard, Host login/dashboard/question editor/game control,
Player waiting room/question view/result/leaderboard.

---

## What's Missing (Known Gaps)

This spec set is functional but not complete. Notable gaps:

- **No unit test specification** — defining test specs that map 1:1 with
  functional specs to guide AI into generating reliable test coverage
  is still a work in progress.
- **No error state catalog** — edge cases like Supabase connection loss,
  Edge Function timeouts, and storage upload failures are handled in code
  but not formally specified.
- **No accessibility spec** — color contrast ratios and screen reader
  behavior are not defined.

---

## Workflow Summary

```
Sunday 1  →  Spec writing with Claude Sonnet 4.6 + GPT-5.4
             (DB schema, product logic, UI token rules — dozens of refinement loops)

Sunday 2  →  Codebase generation with GitHub Copilot
             (Flutter Web frontend, Supabase schema, Edge Functions)

Sunday 3  →  Integration, testing, deployment to Cloudflare Pages
```

---

*Feedback on spec structure, gaps, or SDD workflow is very welcome.*
*Open an issue or leave a comment on the LinkedIn post.*
