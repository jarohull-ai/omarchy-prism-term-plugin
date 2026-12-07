import QtQuick

// Plain-text wrapper enforcing Text.PlainText across the entire plugin so
// untrusted Hyprland window titles, theme names, and config strings can never
// be interpreted as rich text or HTML.
Text {
  textFormat: Text.PlainText
}
