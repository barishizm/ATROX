# Accessibility

ATROX should be usable by everyone who trains. Accessibility barriers are treated as bugs.

## What is supported

- **VoiceOver:** labels on controls, custom actions on set rows, and audio graphs with spoken summaries for the time-series charts.
- **Dynamic Type:** layouts change at the accessibility text sizes.
- **Colour and contrast:** no screen relies on colour alone, and tests check that the palette's text contrast is at least 4.5:1.
- **Reduce Motion and Reduce Transparency** are respected.

The app needs iOS 26 or later on an iPhone. UI tests run Apple's accessibility audit on the main tabs and the active workout.

## Known limits

- VoiceOver, Voice Control and Switch Control have not been fully tested by hand on a device yet.
- Labels inside some charts do not grow with the text size.
- Muscles on the anatomy figure are small touch targets. A full-size list under the figure offers the same choices.

Details for developers are in [`docs/ERISILEBILIRLIK.md`](docs/ERISILEBILIRLIK.md).

## Report a barrier

[Open an issue](https://github.com/barishizm/ATROX/issues/new/choose) or write to hello@atrox.online. Name the screen, the assistive
technology or setting you use, and what got in your way. Please leave personal health details out of public issues.
