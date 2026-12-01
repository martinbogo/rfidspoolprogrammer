# Accessibility Status

Current as of version 1.3.0. The App Review notes for 1.1.0 described the app as fully navigable with VoiceOver. The code has only a few explicit labels, so the 1.3.0 notes do not make that claim.

## Done

- **Haptics** on tag detection, success and failure, with a Settings toggle
- **System text styles** throughout, so Dynamic Type scales most text
- **Standard controls**: menus, forms, steppers, toggles, sheets and confirmation dialogs carry their own labels
- **Explicit labels** on the controls that have no text:
  - Add filament button
  - Color swatch ("Color")
  - Amount menu ("Amount, 1 KG")
- **Status icon** hidden from VoiceOver, since the message beside it says the same thing
- **Light and dark mode** via system colors

## Not done

### VoiceOver
- Toolbar buttons (reset, settings, about) are icon-only and unlabelled
- The tag card is read as separate fragments instead of one summary
- The color swatch does not say which color is selected
- RGB sliders in the color picker are custom drag gestures with no accessibility value or adjustable action
- Preset color buttons do not report the selected state
- The photo color sampler has no VoiceOver equivalent; presets and hex entry are the accessible route
- Temperature badges read as two unrelated elements

### Layout
- The side-by-side Color and Amount cards have not been checked at the largest accessibility text sizes
- The action buttons use a fixed three-column row

### Motion
- Spring animations do not check Reduce Motion

## Suggested order

1. Label the three toolbar buttons
2. Combine the tag card into one element
3. Give the color swatch and presets a value and selected trait
4. Make the RGB sliders adjustable, or replace them with `Slider`
5. Test every screen with VoiceOver and at the largest text size on a device

## Testing

Turn on VoiceOver in Settings > Accessibility, and try each of: select a filament, set color and amount, start a write, read the result, open Status. Repeat with the largest Dynamic Type size.
