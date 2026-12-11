# Legion visual direction

The two supplied reference videos were used as visual direction for the new optional Legion theme. The implementation keeps the existing data-first Buildbook layout, while applying the reference language: near-black background, glass-like panels, mint/teal accents, thin borders, rounded cards, compact navigation pills and restrained glow/motion.

## Nexora theme

Reference: [Nexora dashboard](https://dequintalegione-boop.github.io/Nexora/) and [Halo styles at `7c04064`](https://github.com/dequintalegione-boop/Nexora/blob/7c04064/src/index.css). The deployed dashboard was visually inspected in Edge at 1440 × 950.

- Use the Halo background `#050807`, text `#f2f5f4`, muted text `#8f9a96`, accent `#3ddc97`, and translucent white borders. Card radius is 22px, with subtle inset highlights and drop shadows. Typography uses the reference Inter-first stack with local fallbacks.
- Place navigation on a floating glass rail on desktop and a horizontally scrollable floating bar on narrow screens. Mark the current section with the green edge and softly lit background observed in Nexora. Keep Buildbook's navigation order, tables and domain-specific content.
- Use Halo's slow drifting background, card-local pointer spotlight, spring press feedback, staggered section entrances and scale-in dialogs. Apply entrance motion on route or theme changes so recurring data refreshes do not animate the page.
- In Buildbook these styles are scoped to `data-t="nexora"` and selected through Settings → Appearance. Disable decorative animations for reduced-motion preferences. No external fonts or images are fetched by the theme.

## Tokens

- Background: `#050806`
- Surface: `#0b1210` / secondary surface `#101b17`
- Accent: `#79f1d0`
- Text: `#e8fff7`
- Muted text: `#82a99d`
- Border: `#1d3931`
- Radius: 8–24px, configurable in Settings → Оформление

## Interaction

Legion is opt-in and does not change stored data. Settings are grouped into tabs (Общее, Оформление, Данные, Справочники, Обновления). The appearance tab exposes the Legion palette and card radius; values are persisted in the local profile and update the interface immediately. Motion is disabled automatically when the operating system requests reduced motion.
