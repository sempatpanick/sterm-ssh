---
name: Obsidian Terminal
colors:
  surface: '#0f131c'
  surface-dim: '#0f131c'
  surface-bright: '#353943'
  surface-container-lowest: '#0a0e17'
  surface-container-low: '#181b25'
  surface-container: '#1c1f29'
  surface-container-high: '#262a34'
  surface-container-highest: '#31353f'
  on-surface: '#dfe2ef'
  on-surface-variant: '#bdc8d1'
  inverse-surface: '#dfe2ef'
  inverse-on-surface: '#2c303a'
  outline: '#87929a'
  outline-variant: '#3e484f'
  surface-tint: '#7bd0ff'
  primary: '#8ed5ff'
  on-primary: '#00354a'
  primary-container: '#38bdf8'
  on-primary-container: '#004965'
  inverse-primary: '#00668a'
  secondary: '#b4c5ff'
  on-secondary: '#002a78'
  secondary-container: '#0053db'
  on-secondary-container: '#cdd7ff'
  tertiary: '#56e5a9'
  on-tertiary: '#003824'
  tertiary-container: '#30c88f'
  on-tertiary-container: '#004e34'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#c4e7ff'
  primary-fixed-dim: '#7bd0ff'
  on-primary-fixed: '#001e2c'
  on-primary-fixed-variant: '#004c69'
  secondary-fixed: '#dbe1ff'
  secondary-fixed-dim: '#b4c5ff'
  on-secondary-fixed: '#00174b'
  on-secondary-fixed-variant: '#003ea8'
  tertiary-fixed: '#6ffbbe'
  tertiary-fixed-dim: '#4edea3'
  on-tertiary-fixed: '#002113'
  on-tertiary-fixed-variant: '#005236'
  background: '#0f131c'
  on-background: '#dfe2ef'
  surface-variant: '#31353f'
typography:
  headline-lg:
    fontFamily: Space Grotesk
    fontSize: 32px
    fontWeight: '700'
    lineHeight: 40px
    letterSpacing: -0.02em
  headline-lg-mobile:
    fontFamily: Space Grotesk
    fontSize: 26px
    fontWeight: '700'
    lineHeight: 32px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Space Grotesk
    fontSize: 22px
    fontWeight: '600'
    lineHeight: 28px
    letterSpacing: -0.01em
  headline-sm:
    fontFamily: Space Grotesk
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
  body-lg:
    fontFamily: Geist
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
  body-md:
    fontFamily: Geist
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Geist
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  code-lg:
    fontFamily: JetBrains Mono
    fontSize: 14px
    fontWeight: '500'
    lineHeight: 20px
  code-md:
    fontFamily: JetBrains Mono
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 18px
  code-sm:
    fontFamily: JetBrains Mono
    fontSize: 11px
    fontWeight: '400'
    lineHeight: 16px
  label-md:
    fontFamily: JetBrains Mono
    fontSize: 12px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.04em
  label-sm:
    fontFamily: JetBrains Mono
    fontSize: 10px
    fontWeight: '600'
    lineHeight: 14px
    letterSpacing: 0.06em
rounded:
  sm: 0.125rem
  DEFAULT: 0.25rem
  md: 0.375rem
  lg: 0.5rem
  xl: 0.75rem
  full: 9999px
spacing:
  gutter: 0.75rem
  gutter-tablet: 1rem
  margin: 1rem
  margin-tablet: 1.5rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1.25rem
  space-xl: 2rem
---

## Brand & Style

This design system targets infrastructure engineers, system administrators, and developers managing critical production environments from mobile devices. The visual identity draws from modern GPU-accelerated terminal emulators and telemetry command centers: disciplined, hyper-focused, and unmistakably technical. 

The aesthetic blends high-contrast dark minimalism with precision developer-tool ergonomics. It strips away ornamental flourishes in favor of structured data density, razor-sharp typographic hierarchy, and unambiguous system status communication. The emotional response is one of total control, operational confidence, and zero-latency responsiveness in mission-critical remote sessions.

## Colors

The palette is engineered specifically for deep OLED displays, preserving battery during prolonged terminal sessions while eliminating eye fatigue.

- **Base Surfaces**: The foundational canvas begins at `#090d16` (void black-blue), stepped upward through tonal surface elevations: `#0e1726` (surface container lowest), `#161f30` (surface container mid), and `#1e293b` (surface container high/active).
- **Core Accents**: `#38bdf8` (Electric Cyan) acts as the primary accent for active cursors, active tab indicators, and critical callouts. `#2563eb` provides deep kinetic grounding for focused borders and primary touch triggers. Secondary active states employ `#60a5fa` and `#3b82f6`.
- **Text & Foreground**: Uncompromising legibility with high contrast. High-emphasis copy and command prompts use `#f8fafc`. Secondary telemetry and labels use `#e2e8f0`. Dimmed metadata, timestamp headers, and inactive flags rely on `#94a3b8`.
- **Telemetry & Status**: Exact status signaling with strict role delineation:
  - **Connected / Online / Normal**: `#10b981` (Emerald Green)
  - **Warning / Degraded / Auth Challenge**: `#f59e0b` (Amber)
  - **Error / Disconnected / Kill Signal**: `#ef4444` (Rose Red)

## Typography

The type system is built on a tripartite hierarchy balancing technical precision, rapid readability, and terminal authenticity:

- **Headlines (`Space Grotesk`)**: Provides an authoritative, futuristic, yet restrained technical presence for screen titles, session management sheets, and host server identities.
- **Interface Body (`Geist`)**: Delivers neutral, pristine legibility for settings, configuration notes, identity credential forms, and navigation menus.
- **Terminal & Telemetry (`JetBrains Mono`)**: Applied to all command-line streams, IP addresses, SSH fingerprints, port parameters, system metrics, and tabular server metadata.

Tabular figures must be enforced on all numeric values within `JetBrains Mono` and `Geist` to prevent jitter during live CPU/memory streaming or active ping telemetry.

## Layout & Spacing

The layout model is optimized for high-density mobile displays where rapid single-hand execution and vertical screen conservation are essential.

- **Grid Structure**: On mobile viewports, the interface adheres to a single-column continuous layout with strict structural paddings (`margin: 1rem`). On tablet or foldable displays, it unlocks a 12-column adaptive grid supporting split-pane operations (e.g., active session on the right 8 columns, multi-host manager on the left 4 columns).
- **Rhythm & Touch Densities**: Spacing distances prioritize information packing without compromising touch accuracy. Compact list views use `space-sm` gaps, while section partitions utilize `space-xl`.
- **Keyboard & Accessory Row**: Terminal views reserve a sticky bottom bar strictly 44px in height with `space-xs` item spacing for modifiers (`Ctrl`, `Alt`, `Esc`, `Tab`, pipe `|`, and arrow shortcuts), ensuring zero overlap with native virtual keyboards.

## Elevation & Depth

Visual hierarchy does not rely on diffused drop shadows, which dilute the sharpness of technical interfaces. Instead, the design system utilizes **tonal stratification** accompanied by **precision micro-borders**:

- **Ground Plane (Level 0)**: The terminal viewport and primary canvas sit at `#090d16`.
- **Nested Card Surface (Level 1)**: Grouped lists, host entries, and key vaults sit at `#0e1726` with a 1px border rendered in `#1e293b`.
- **Elevated Modals & Popovers (Level 2)**: Action sheets, quick switcher dialogs, and accessory palettes sit on `#161f30` with an outer 1px structural stroke of `#2563eb` at 40% opacity and a directional top-edge highlight (`#38bdf8` at 20% opacity).
- **Active Focus & Hover States**: Elements express engagement through an instantaneous high-contrast outline (`#38bdf8`, 1px solid) and a hairline inset border rather than outward ambient blur.

## Shapes

The interface embraces a disciplined, tight geometric aesthetic (`roundedness: 1`). 

- Default elements (input fields, session list cards, key chips) have a radius of `0.25rem` (4px).
- Container blocks, contextual flyouts, and modal bottoms scale to `0.5rem` (8px).
- Large view surfaces and terminal buffer envelopes cap at `0.75rem` (12px).
- Pill shapes are strictly forbidden except for live status pings (e.g., green activity dots), retaining a rigid, architectural developer feel across all interactive controls.

## Components

### Buttons & Interactive Controls
- **Primary Actions (e.g., Connect, Save Key)**: Background `#2563eb`, high-contrast text `#f8fafc`, 4px corner radius. On active press, shifts to `#38bdf8` with an interior mono label.
- **Secondary Actions (e.g., Duplicate, Clone Config)**: Background `#161f30`, border 1px solid `#1e293b`, text `#e2e8f0`.
- **Destructive Actions (e.g., Kill Process, Disconnect)**: Transparent background, 1px solid `#ef4444` border, text `#ef4444`. On active state, floods with `#ef4444` at 15% opacity.

### Host & Session Cards
- **Architecture**: Enclosed container `#0e1726` bounded by `#1e293b` 1px border.
- **Layout**: Top row features the host alias (`headline-sm`) alongside a real-time status pill dot (`#10b981` online, `#ef4444` unreachable). Sub-row contains the monospaced address string (`user@192.168.1.1:22` in `code-md` `#38bdf8`) paired with ping latency (`24ms` in `label-sm` `#94a3b8`).

### Input Fields & Parameter Forms
- **Shell**: Background `#090d16` embedded into `#0e1726` containers. 1px border `#1e293b`.
- **Text & Focus**: User entry text displayed in `code-lg` (`#f8fafc`). Focus state activates a 1px border of `#38bdf8` and an ambient background tint of `#161f30`.
- **Prefix Labels**: Static technical prefixes (such as `ssh://`, `port:`, `id_ed25519:`) render in `JetBrains Mono` muted `#94a3b8`.

### Status Badges & Chips
- Compact, dense pills using `label-sm` typography in all caps (`UPTIME`, `ROOT`, `ACTIVE`).
- Background sits at 10% opacity of the associated state color with a 1px border at 30% opacity (e.g., Emerald badge: background `rgba(16, 185, 129, 0.1)`, border `rgba(16, 185, 129, 0.3)`, text `#10b981`).

### Terminal Buffer Window
- Canvas `#090d16`, edge padding `0.5rem`, text `#f8fafc` using `JetBrains Mono`.
- Block cursor styled in solid `#38bdf8` with an active 1Hz blink rate.
- Selection range highlighted via `rgba(56, 189, 248, 0.25)` overlay.
- Extended modifier key bar positioned above the soft keyboard with `#161f30` tiles and `#38bdf8` active legends.