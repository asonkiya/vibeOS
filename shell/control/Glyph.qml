import QtQuick
import qs

// A Font Awesome 7 (solid) icon. Brands (e.g. Bluetooth) via `brand: true`.
Text {
  property string glyph
  property bool brand: false
  property real size: Theme.fontSize
  text: glyph
  color: Theme.text
  font { family: brand ? "Font Awesome 7 Brands" : "Font Awesome 7 Free"; styleName: brand ? "Regular" : "Solid"; pixelSize: size }
}
