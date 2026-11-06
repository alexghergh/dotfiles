# Desktop palette

A warm light color scheme, based on Primary's light palette
(https://github.com/primary-theme/obsidian) with more saturated creams, so
backgrounds read as warm rather than white. `palette.json` holds every value;
this file describes what each one is for.

## Roles

**Backgrounds** go from lightest to darkest, so stacked areas stay apart:

| Key | Use |
| --- | --- |
| `page` | main content |
| `sidebar` | side panes |
| `bar` | title bars, tab bars, icon strips |
| `subtle` | a slightly raised area inside a pane |
| `hover` | a hovered row or button |
| `selected-unfocused` | the selected row while its pane doesn't have focus |

**Borders**: `light` between panes and rows, `medium` around fields and buttons,
`strong` for emphasis.

**Text**: `normal` for body text, `secondary` for headings in the interface,
`muted` and `dim` for dates and metadata, `faint` for disabled items and
placeholders.

**Accent** is orange:

- `color` for small accents that have to stay visible: icons, focus outlines,
  the active tab line, checkboxes.
- `solid` for small filled shapes with cream text, like count badges.
- `text` for colored text: links, headings, highlighted items.
- `selection` for selected rows and the main button. It is a wash of the palest
  orange over `page`, with `normal` text on top.

**Markers**: `unread` for unread dots, `new` for new-item stars, drawn with a
`new-outline` edge.

**Hues** are six colors, each in four steps from palest (`10`) to deepest
(`40`):

- `10` as fills: tinted backgrounds, dots, washes.
- `20` and `30` as solid accents.
- `40` as text on light backgrounds.

`category-cycle` is the order for anything colored by position, like folders, so
that neighbors never share a hue.

## Usage

1. Interface surfaces use only the creams, browns and the orange accent. Blue,
   green and purple appear only as soft tints for telling categories apart.
2. A pale step as text is unreadable on the creams, and a deep step as a large
   fill is too loud; pick the step by how much area it covers.
3. The accent `color` stays a real orange. Applications often draw icons and
   outlines in their accent color, and a pale wash makes those disappear.
4. Content that brings its own colors, like an email body or a web page, stays
   as it is. The creams are light enough to sit next to white.
