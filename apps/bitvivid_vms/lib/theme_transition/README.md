# Themes and Liquid Ink Reveal

BitVivid VMS uses a token palette (5 colour themes × Light/Dark) and an organic ink reveal when switching.

## Tokens

Every UI colour comes from `ThemeTokens` in `lib/theme_tokens.dart`. `Midnight` maps those tokens onto the existing screens.

| Neutrals | Light | Dark |
|---|---|---|
| Background | `#F5F7FA` | `#0F1115` |
| Surface | `#FFFFFF` | `#171A21` |
| SurfaceAlt | `#EEF1F5` | `#1F232C` |
| SurfaceRaised | `#FFFFFF` | `#232833` |
| Border / BorderStrong | spec values, auto-lifted to 3:1 vs Surface | same |
| TextPrimary / Secondary / Disabled | `#111827` / `#4B5563` / `#9CA3AF` | `#F3F4F6` / `#A7AFBD` / `#6B7280` |

| Colour theme | Accent light | Accent dark |
|---|---|---|
| Royal | `#3F51D8` | `#8C9BFF` |
| Ocean | `#0369A1` | `#38BDF8` |
| Forest | `#15803D` | `#4ADE80` |
| Ember | `#C2410C` | `#FB923C` |
| Graphite | `#374151` | `#CBD5E1` |

Status colours (Success, Warning, Danger, Info, Neutral) are shared so alarms stay readable in every theme.

### Adding a colour theme

1. Append an `AccentTheme` to `kAccentThemes` in `theme_tokens.dart`.
2. Confirm `test/theme_tokens_test.dart` contrast pairs still pass.
3. No other file should introduce a new `Color(0x…)`.

## Apply path

`ThemeTransitionService.applySelection` is the only entry that changes theme resources:

1. Resolve Light / Dark / System (System follows Windows app mode).
2. Ignore the request if it matches the already-active effective theme.
3. Cover the window with the snapshot (or start layered interpolation), then commit tokens in place (no widget rebuild of players).
4. Play **one** overlay run per request (`runId`). MaterialApp theme animation is disabled so it cannot fade in parallel.
5. Persist only for Apply Theme and the Light/Dark/System control — colour-chip clicks preview.
6. A newer request cancels in-flight waits and replaces the pending target; it does not stack a second overlay.

## Transitions

All effects go through `ThemeTransitionService.applySelection`. Snapshot effects punch `media_kit` textures out of the capture. The overlay ignores pointers. Rapid clicks still finish with a 320 ms Smooth Fade. Preview Transition plays only in the Live Preview pane.

| Effect | Default | Notes |
|---|---|---|
| Liquid Ink Reveal | 2300 ms | Organic field + marching squares. No easing. Origin defaults to the control. |
| Smooth Fade | 320 ms | Snapshot opacity. Easing default Linear (unchanged look). |
| Directional Wipe | 600 ms, Ease In-Out | Linear mask. Direction + edge softness (100% = 25% of travel). |
| Circular Reveal | 700 ms, Ease In-Out | Radial mask from origin. Softness 100% = 120 px rim. |
| Frosted Glass Reveal | 650 ms, Ease Out | Blur + tint on the snapshot only. Drops to 8 px then Fade if frames miss 60 fps. |
| Gradient Sweep | 900 ms, Ease In-Out | Snapshot mask + accent (or custom) band, 10–60% wide, off-screen at both ends. |
| Layered Surface | 900 ms, Ease Out | No snapshot. Token groups Background → Navigation → Header → Cards → Content. |
| None | instant | Duration and delay unused. |

Math for wipe, circle, sweep, spring and layer timing lives in `effect_math.dart` (no widgets).

### Adding another effect

1. Add an enum value on `ThemeTransitionEffect` (keep Liquid Ink, Fade and None semantics).
2. Add duration range, defaults and `copyWith` routing in `theme_transition_settings.dart`.
3. Add mask/timing functions in `effect_math.dart` and a `ThemeTransitionKind` + painter branch.
4. Dispatch from `kindForEffect` in the service. Snapshot effects reuse `captureThemeSnapshot`; layered-style effects interpolate `ThemeTokens`.
5. Show only the options that apply on the Appearance card.
6. Cover the maths and settings fallbacks in `test/effect_math_test.dart`.

## Persistence

SharedPreferences (existing client store):

- `themeId`, `darkMode`, `themeFollowSystem`
- `themeTransitionEffect`, per-effect durations, easings, origin, direction, softness, blur, gradient colours, band width, layer stagger/order
- `themeInkDurationMs`, `themeFadeDurationMs`, `themeAnimationDelayMs` (legacy keys still load)
- `themeDeferredViews`

Missing or out-of-range values clamp to defaults: System/Royal is not forced; mode stays as stored, colour theme Royal (0), Liquid Ink, 2300 ms, 80 ms.

Deferred views keep the previous look until the next app start (shift boundary in this client is process restart). A deferred switch uses a 320 ms fade, never ink.

## Known limits

- There is no TypeScript reference engine in this repo; visual parity with `ink-theme-toggle.html` has not been frame-compared.
- Dual live themes (one deferred view on the old palette while the rest have switched) are not possible with the global `Midnight` bus. Overrides persist and apply at restart.
- Lite windows are separate processes and do not animate with the main window.
- 4K / high-DPR frame times depend on the GPU; if capture fails the theme still applies instantly.
