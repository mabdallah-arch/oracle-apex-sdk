# APEX UX & Style Guide

Status: v2.0 — the house standard, derived from the **common** look-and-feel shared by every
production app (`f104`, `f107`, `f108`, `f109`, `f111`) on `LM_PROD_DBCS`. Apply this whenever
building APEX with the `oracle-apex-expert` skill so every new app matches the house standard.

APEX target: **24.2** (forward-compatible with 26.1). Theme: **Universal Theme (42)**.

> Explicitly **not** the standard: f111 *Technical Support System* pages **7–8** (custom dark
> dashboard with gradient KPI cards and a private `--lm-` CSS palette). Those are a one-off and
> are excluded. Do not reuse that dark/gradient styling in new work.

---

## 1. Foundation (verified identical across all apps)

| Setting            | House standard                                            |
|--------------------|-----------------------------------------------------------|
| Theme              | Universal Theme, `theme_id = 42`                          |
| Theme style        | **Redwood Light**                                         |
| Redwood pillar     | **`rw-pillar--ocean`** — present, unchanged, in every app |
| Modes              | **Light** header / nav / body. No dark mode in standard pages. |
| Page template opts | `#DEFAULT#`; mobile pages may add `js-pageStickyMobileHeader` |
| Navigation         | **Left-side Navigation Menu**; Navigation Bar as a **LIST** |
| Logo / branding    | **Text logo = the application name** (`p_logo_type='T'`)  |
| Breadcrumb         | On every page (`NATIVE_BREADCRUMB`)                       |
| Language           | `en`, LTR. Keep markup RTL-ready (no hard-coded left/right). |

Set these at app creation; do not deviate without a documented reason.

## 2. Branding

- **App name is the brand**: the top-left logo is the text of the application name
  (e.g. "Vendor Management", "Financial Data Hub", "Inventory Serials").
- No image logos in the standard (one app used image+text; the standard is text).
- Keep the Redwood **ocean** accent everywhere — it is the single house accent color. Do not
  introduce per-app accent colors.
- App icon/launch tile: use the Redwood/UT default styling; name matches the app.

## 3. Navigation & page structure

- **Left navigation menu** drives module sections; short labels, icon + text.
- **Navigation bar** (top-right) is a LIST: user menu, sign-out, environment indicator.
- Standard page anatomy:
  1. **Breadcrumb** (top, every page)
  2. Optional **Faceted Search** / filter region (left or top)
  3. Primary content region (report / form / cards)
  4. Actions live in the **region header**, not scattered in the body.

## 4. Components — what to use, when

| Need                         | House component (source type)            | Notes |
|------------------------------|------------------------------------------|-------|
| List / browse records        | **Interactive Report** (`NATIVE_IR`)     | The backbone of every app. Add a **Display Selector** to toggle views. |
| Filter a large list          | **Faceted Search** (`NATIVE_FACETED_SEARCH`) | Left-hand facets. |
| Visual / tile listing        | **Cards** (`NATIVE_CARDS`)               | Catalogs, selectable entities. |
| Inline multi-row edit        | **Interactive Grid** (`NATIVE_IG`)       | Use sparingly; prefer IR + drawer form. |
| Create / edit one record     | **Form** (`NATIVE_FORM`) in a **Drawer dialog** (§6) | Submit calls the package; no logic in page. |
| Navigation lists / menus     | **List** (`NATIVE_LIST`)                 | |
| Charts (when needed)         | **JET Chart** (`NATIVE_JET_CHART`)       | Standard Redwood-light regions — **not** the f111 dark/gradient style. |
| Custom HTML blocks           | **Dynamic Content** / PL/SQL             | Keep on-brand: flat, ocean accent, UT colors. |

## 5. Buttons (house standard)

- **Default size is large:** `t-Button--large` (by far the most used option).
- **Primary action:** Hot button (`t-Button--hot`) — one per region/dialog.
- **Destructive:** `t-Button--danger` (delete, disable).
- **Subtle / inline:** `t-Button--noUI` or `t-Button--link`.
- **With icons:** `t-Button--iconLeft` (+ `t-Button--mobileHideLabel` to collapse to icon on mobile).
- Place primary/secondary actions in the **region header**; `t-Button--stretch` for full-width
  actions inside drawers.

## 6. Dialogs — right pull-out Drawer (standard)

All create/edit and detail dialogs use the **Drawer that pulls out from the end**:
```
Dialog template options: #DEFAULT#:js-dialog-class-t-Drawer--pullOutEnd:js-dialog-class-t-Drawer--<size>
```
Size guide: `--sm` (single field / confirm), `--md` (typical form), `--lg`, `--xl` (wide / multi-column).
Forms submit by calling the entity package (`XX<MOD>_<NAME>_PKG`) and return
`P_STATUS_CODE`/`P_MESSAGE`, shown as a success/error notification.

## 7. Common region template options (house defaults)

Apply these so regions look consistent across apps:
- `t-Region--scrollBody` for long content; `t-Region--noPadding` for edge-to-edge tables.
- `t-Region--removeHeader` / `t-Region--noUI` for chrome-less embedded regions.
- Forms: `t-Form--xlarge` field sizing, `t-Form--stretchInputs`, `t-Form--slimPadding` for dense forms.
- Collapsible side regions: `is-collapsed` initial state where appropriate.

## 8. Typography & color

- **Body type:** Redwood default (Oracle Sans). Do not override globally.
- **Accent:** Redwood **ocean** pillar only. No ad-hoc accent colors.
- **Semantic colors:** use Universal Theme's built-in success / warning / danger; pair color with
  an icon or text (never color alone).
- If summary numbers (KPIs) are needed on a standard page, present them the **on-brand light**
  way — flat UT cards / Badge List with the ocean accent (see `assets/apex/sdk-theme.css`) —
  **not** the excluded f111 gradient/dark cards.

## 9. How to apply this with `oracle-apex-expert`

When generating any APEX page/app, instruct the skill to:
1. Use Theme 42 / Redwood Light / **ocean** pillar; left nav; **text logo = app name**; breadcrumb per page.
2. Use IR + Faceted Search for lists; Cards for catalogs; Forms in `--pullOutEnd` drawers.
3. Default buttons to `t-Button--large`, one `--hot` primary, `--danger` for destructive.
4. Put **no business logic in the page** — call `XX<MOD>_<NAME>_PKG` and bind results.
5. Keep everything **light and flat** with the ocean accent. Do **not** use the f111 p7–8
   dark/gradient dashboard styling.

## 10. Accessibility & responsiveness
- Keep label/value pairs; don't rely on color alone.
- `t-Button--mobileHideLabel` and `js-pageStickyMobileHeader` for mobile.
- Avoid hard-coded `left/right` in custom CSS so layouts can flip to RTL when needed.
