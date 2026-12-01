# Accessibility Status

Current as of version 1.4.0. The App Review notes for 1.1.0 described the app as fully navigable with VoiceOver. The code has only a few explicit labels, so the 1.3.0 notes do not make that claim.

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

## Added in 1.3.1 and 1.4.0

- Labels on the toolbar buttons (reset, spools, settings, about), the library button and the format menu
- The tag card reads as one element
- The color swatch announces its hex value; presets report the selected state
- RGB sliders are adjustable with VoiceOver swipes
- Detail and temperature rows read as one element each

## Not done

- The photo color sampler has no VoiceOver equivalent; presets and hex entry are the accessible route
- The side-by-side Color and Amount cards have not been checked at the largest accessibility text sizes
- Spring animations do not check Reduce Motion
- Nothing has been tested with VoiceOver running

## Suggested order

1. Test every screen with VoiceOver and at the largest text size on a device
2. Respect Reduce Motion
3. Stack Color and Amount vertically at accessibility sizes

## Testing

Turn on VoiceOver in Settings > Accessibility, and try each of: select a filament, set color and amount, start a write, read the result, open Status. Repeat with the largest Dynamic Type size.
