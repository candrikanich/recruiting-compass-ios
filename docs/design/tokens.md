# Design Tokens: iOS

Source of truth: `TheRecruitingCompass/TheRecruitingCompass/Core/Theme/AppColors.swift` (colors) and `View+BrandShadow.swift` (shadows).
Mirrors web `docs/design/tokens.md`, except that iOS also has dark mode.

## Role discipline

- Forest = actions, links, focus, selected. Anchor 600 = logo green.
- Gold = the single accent. Clay = third categorical hue only.
- Emerald / orange / red = success / warning / error only.
- Everything else is the warm stone neutral ramp (`Brand.slate*`). No decorative gradients.
- Never write raw hex or system hues (`.red`, `.green`, `.blue`) in views. Use `Color.Brand.*`, the adaptive aliases below, or `BadgeColor`.

## Brand palette (`Color.Brand.*`, raw, not adaptive)

| Ramp | Steps (hex) |
|------|-------------|
| forest | 50 f3f7f1, 100 e3ede0, 200 c6dbbf, 300 9fc194, 400 6f9e62, 500 4a7d3f, 600 2d5a27, 700 254b20, 800 1d3b19, 900 152b12 |
| gold | 100 f5eedc, 200 ebdcb8, 400 c4a46b, 500 b08a45, 600 8b6914, 700 6f5410, 900 3d2e09 |
| clay | 100 f2e6dc, 600 6b4423, 700 573719 |
| emerald | 100 d1fae5, 200 a7f3d0, 500 10b981, 600 059669, 700 047857, 800 065f46, 900 064e3b |
| orange | 100 ffeee5, 200 fed7aa, 500 f97316, 600 ea580c, 700 c2410c, 800 9a3412, 900 7c2d12 |
| red | 100 fee2e2, 200 fecaca, 400 f87171, 500 ef4444, 600 dc2626, 700 b91c1c, 900 7f1d1d |
| slate (stone) | 50 fafaf8, 100 f5f5f0, 200 e7e5e0, 300 d6d3cd, 400 a8a29e, 500 6b645f, 600 57534e, 700 44403c, 800 292524, 900 1c1917 |

Gold 400 is 2.37:1 on white: decoration only. Use gold 600+ for text on light surfaces.

## Adaptive status colors (light / dark)

Dark values are lifted so small text stays at 4.5:1 or better on `Surface.card` (#1C1917) and `Surface.background` (#0C0A09). `StatusColorContrastTests` pins this.

| Token | Light | Dark |
|-------|-------|------|
| `errorRed`, `Semantic.danger` | red600 | red400 |
| `errorBackground` | red100 | red900 at 30% |
| `errorBorder` | red200 | red700 at 60% |
| `warningOrange` | orange700 | orange500 |
| `Semantic.warning` | orange600 | orange500 |
| `warningBackground` | orange100 | orange900 at 30% |
| `warningBorder` | orange200 | orange800 at 60% |
| `successGreen`, `Semantic.success` | emerald600 | #2fb386 |
| `amberGold` | #b45309 | #deb241 |
| `Surface.warningCTA` | #D97706 | #D99727 |

A solid red fill behind white text uses `Brand.red600` directly, not `errorRed`, so it keeps 4.5:1 in dark mode.

## Other adaptive aliases

| Token | Light | Dark |
|-------|-------|------|
| `accentPrimary` (tints, links, icons) | forest600 | forest400 |
| `accentFill` (solid fill behind white text) | forest600 | forest500 |
| `nearBlack` | slate900 | slate50 |
| `secondaryText`, `iconGray` | slate500 | slate400 |
| `tertiaryText` | slate600 | slate400 |
| `Text.primary` / `Text.secondary` / `Text.muted` | slate900 / slate700 / slate500 | slate50 / slate300 / slate400 |

## Surfaces

| Token | Light | Dark |
|-------|-------|------|
| `Surface.background` | #F5F5F0 | #0C0A09 |
| `Surface.card` | #FFFFFF | #1C1917 |
| `Surface.muted` | #ECEBE5 | #292524 |
| `Surface.border` / `borderStrong` | warm ink 12% / 22% | white 10% / 20% |
| `Surface.brandTint` / `brandTintBorder` / `onBrandTint` | forest50 / forest200 / forest700 | forest900 / forest700 / forest200 |
| `Surface.warningTint`, `successTint` | #FFFBEB, #F0FDF4 | #3A2A0A, #0F2E1C |

## Categorical (`Color.Category.*`)

forest, gold, clay, slate, orange. Adaptive so hues stay legible on dark cards.

## Shadows (`View+BrandShadow.swift`)

Shadow hue is warm stone (41, 37, 36), layered as a tight contact shadow plus a wide ambient one.

| Modifier | Layers |
|----------|--------|
| `brandShadowSm` | contact 8% r3 y1, ambient 4% r12 y4, plus a 6% stroke |
| `brandShadowMd` | 10% r8 y4, 6% r2 y1 |
| `brandShadowLg` | contact 14% r2 y1, ambient 10% r24 y12 |

Never use a bare `.shadow(` in a view.
