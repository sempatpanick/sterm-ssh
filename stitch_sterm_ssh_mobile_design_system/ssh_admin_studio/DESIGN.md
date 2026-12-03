---
name: SSH Admin Studio
colors:
  surface: '#f8f9ff'
  surface-dim: '#cbdbf5'
  surface-bright: '#f8f9ff'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#eff4ff'
  surface-container: '#e5eeff'
  surface-container-high: '#dce9ff'
  surface-container-highest: '#d3e4fe'
  on-surface: '#0b1c30'
  on-surface-variant: '#434655'
  inverse-surface: '#213145'
  inverse-on-surface: '#eaf1ff'
  outline: '#737686'
  outline-variant: '#c3c6d7'
  surface-tint: '#0053db'
  primary: '#004ac6'
  on-primary: '#ffffff'
  primary-container: '#2563eb'
  on-primary-container: '#eeefff'
  inverse-primary: '#b4c5ff'
  secondary: '#4648d4'
  on-secondary: '#ffffff'
  secondary-container: '#6063ee'
  on-secondary-container: '#fffbff'
  tertiary: '#006242'
  on-tertiary: '#ffffff'
  tertiary-container: '#007d55'
  on-tertiary-container: '#bdffdb'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#dbe1ff'
  primary-fixed-dim: '#b4c5ff'
  on-primary-fixed: '#00174b'
  on-primary-fixed-variant: '#003ea8'
  secondary-fixed: '#e1e0ff'
  secondary-fixed-dim: '#c0c1ff'
  on-secondary-fixed: '#07006c'
  on-secondary-fixed-variant: '#2f2ebe'
  tertiary-fixed: '#6ffbbe'
  tertiary-fixed-dim: '#4edea3'
  on-tertiary-fixed: '#002113'
  on-tertiary-fixed-variant: '#005236'
  background: '#f8f9ff'
  on-background: '#0b1c30'
  surface-variant: '#d3e4fe'
  terminal-bg: '#0b0f19'
  terminal-fg: '#e2e8f0'
  terminal-cursor: '#60a5fa'
  prod-crimson: '#dc2626'
  staging-amber: '#d97706'
  dev-emerald: '#16a34a'
  island-bg: '#0f172a'
typography:
  headline-lg:
    fontFamily: Inter
    fontSize: 36px
    fontWeight: '600'
    lineHeight: 44px
    letterSpacing: -0.02em
  headline-lg-mobile:
    fontFamily: Inter
    fontSize: 26px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 28px
    letterSpacing: -0.015em
  headline-sm:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
    letterSpacing: '0'
  body-md:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: '0'
  body-sm:
    fontFamily: Inter
    fontSize: 11px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: '0'
  label-lg:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: '0'
  label-caps:
    fontFamily: Inter
    fontSize: 10px
    fontWeight: '600'
    lineHeight: 14px
    letterSpacing: 0.05em
  mono-terminal:
    fontFamily: JetBrains Mono
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 18px
    letterSpacing: '0'
  mono-badge:
    fontFamily: JetBrains Mono
    fontSize: 10px
    fontWeight: '500'
    lineHeight: 14px
    letterSpacing: '0'
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 0.875rem
  margin: 1.5rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1rem
  space-xl: 1.5rem
---

## Brand & Style

This design system embodies a **precision-engineered, local-first infrastructure workbench**—combining the crisp, daylight-friendly clarity of modern developer admin consoles with the high-contrast authority of a dedicated SSH and SFTP operations cockpit. It targets systems administrators, DevOps engineers, and backend developers who manage multi-environment servers and require both high information density and operational safety.

The aesthetic blends **Corporate / Modern** structure with **Minimalism** and **High-Contrast** technical surfaces:
- **Light Studio Default:** An airy, cool-mist canvas paired with pure alabaster cards and hairline slate borders, avoiding cliché "hacker black" chrome.
- **Dark Studio Mode:** A low-glare obsidian canvas with elevated slate cards for late-night incident response.
- **Operational Safety:** High-contrast dark terminal panes sit cleanly inside the studio frame, accented by semantic environment stripes (`PROD`, `STAGING`, `DEV`) so operators never mistake a production shell for a sandbox.

## Colors

The palette defaults to **Light Studio** (`#f4f6f9` Cool Mist canvas, `#ffffff` Pure Alabaster cards, `#f1f5f9` Slate Frost subtle tracks) and supports **Dark Studio** (`#0f1117` Deep Obsidian canvas, `#141720` Midnight Slate rail, `#171b26` Elevated Charcoal cards).

- **Primary (`#2563eb` Light / `#60a5fa` Dark):** Cobalt Blue drives active navigation indicators, primary CTAs, focus rings, and selected session tabs, paired with `#eff6ff` soft fills.
- **Secondary (`#6366f1`) & Tertiary (`#10b981`):** Linear Indigo and Mint Emerald serve as customizable accent presets and secondary data-visualization highlights.
- **Neutral (`#64748b`):** Cool Pewter anchors muted helper text, inactive icons, keyboard shortcut caps, and section eyebrows, while `#0f172a` (Light) and `#f3f4f6` (Dark) handle primary headings.
- **Semantic & Terminal Roles:** `prod-crimson` (`#dc2626`), `staging-amber` (`#d97706`), and `dev-emerald` (`#16a34a`) communicate environment safety and SFTP transfer states. `terminal-bg` (`#0b0f19`) and `terminal-fg` (`#e2e8f0`) provide an accessible, high-contrast emulation surface regardless of the outer studio theme.

## Typography

This design system pairs **Inter** for all administrative chrome with **JetBrains Mono** for technical identifiers, keyboard shortcuts, byte counters, and terminal emulation.

- **Administrative Hierarchy:** `headline-sm` (`14px`, Semibold) anchors card titles, modal headers, and the top brand mark. `body-md` (`12px`) and `label-lg` (`12px`, Medium) serve as the workhorse scale for sidebar navigation, form inputs, host tables, and SFTP file listings.
- **Technical Alignment:** `mono-badge` (`10px`) ensures numeric telemetry—such as transfer speeds (`MB/s`), latency (`ms`), and badge counts—aligns cleanly without jitter during live updates. `mono-terminal` (`13px`) governs the SSH emulator grid with adaptive ANSI contrast clamping.

## Layout & Spacing

The layout uses a **fluid grid** anchored by a rigid desktop application shell: a persistent `44px` top session tab strip, a collapsible left navigation rail (`208px` expanded / `58px` collapsed), and a fluid main stage. All spacing snaps to a `4px` (`0.25rem`) base unit.

- **Grid & Form Rhythm:** Settings pages and editor modals use a 2-column fluid grid with `0.875rem` (`14px`) gutters and `1rem` (`16px`) internal card padding.
- **Responsive Adaptation:**
  - **Desktop (`>= 1024px`):** Full expanded `208px` sidebar, multi-pane split terminals, and side-by-side dual-pane SFTP browsers.
  - **Tablet (`768px – 1023px`):** Sidebar auto-collapses to `58px` icon-only mode with hover tooltips to preserve horizontal terminal real estate.
  - **Mobile (`< 768px`):** Multi-column forms stack into a single column, `headline-lg` scales down to `headline-lg-mobile`, and outer margins tighten to `1rem`.

## Elevation & Depth

Visual hierarchy relies on **tonal layers** and **low-contrast outlines** rather than heavy drop shadows, keeping dense operational tables crisp and scannable.

- **Surface Tiers & Ghost Borders:** Cards (`#ffffff` in Light, `#171b26` in Dark) sit on the recessed canvas (`#f4f6f9` / `#0f1117`) separated by `1px` hairline borders at `10%` opacity (`#19202e1a` Light / `#ffffff17` Dark).
- **Ambient Shadows:** Modals, unlock dialogs, and the floating Transfer Island popover use extra-diffused ambient shadows over a `48%` black scrim (`hsla(0, 0, 0, 0.48)`) to establish clear foreground focus.

## Shapes

The design system uses a **Rounded** shape language (`0.5rem` / `8px` standard) that softens technical density without feeling casual.

- **Controls & Inputs (`8px`):** Buttons, text fields, and segmented tab items use `0.5rem` corners (`6px` for compact toolbar icon buttons).
- **Cards & Modals (`12px`–`16px`):** Standard admin cards use `12px` (`0.75rem`) corners, while elevated modals and the floating Transfer Island use `16px` (`1rem`) corners.
- **Pills & Badges (`9999px`):** Status dots, environment safety badges (`PROD`, `STAGING`, `DEV`), and active navigation indicators use full pill rounding.

## Components

- **Buttons:** Primary CTAs use solid `primary` fill with `#ffffff` semibold text and `8px` corners. Secondary buttons use subtle surface fills with `1px` strong borders. Destructive actions (e.g., Lock Vault) rest in muted neutral text and shift to `prod-crimson` soft fill on hover.
- **Chips & Safety Badges:** Environment badges (`PROD`, `STAGING`, `DEV`) and keyboard shortcut caps (`Ctrl+K`) use `10px` uppercase or monospace text with soft semantic backgrounds.
- **Lists & Host Tables:** Left-aligned rows with `4px`–`8px` internal gaps, right-aligned monospace telemetry (RTT, port, status), and optional compact-density mode.
- **Checkboxes & Radio Buttons:** `16px` controls with `1px` strong borders, transitioning to solid `primary` fill with crisp white checkmarks or inner dots when selected.
- **Input Fields:** `34px` height (`26px` compact) with `1px` border and `10px` horizontal padding. On focus, the border shifts to `primary` and a `2px` bottom accent bar animates outward from `0%` to `100%` width.
- **Cards:** `16px` internal padding, `1px` hairline border, and `12px` corners.
- **Domain-Specific Components:**
  - **Top Session Tab Strip (`44px`):** Houses the `Vault` home pill, draggable SSH/local terminal tabs, `[+]` trigger, and the SFTP Transfer Island pill.
  - **Split-Pane SSH Terminal:** Supports nested horizontal/vertical splits with per-pane headers showing hostname, environment safety badge, recording indicator, and broadcast-input toggle.
  - **Dual-Pane SFTP & Transfer Island:** Side-by-side file tables with `4px` rounded progress bars, live `MB/s` telemetry, and 1-click retry chips.