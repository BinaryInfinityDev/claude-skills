# Documentation — text-canonical diagrams

A diagram in committed documentation is a picture of something already written down. The text is the source of truth;
the picture is a rendering of it.

## Text first

- **Write the text representation before the visual** — a list, a table, or a diagram source (Mermaid, PlantUML, D2,
  Graphviz) in the document itself. A reader with no image support, a screen reader, a search, and a diff all see the
  text.
- **Embed the text accessibly** beside every rendered image: the diagram source in a collapsed block or directly under
  the image, and alt text that states what the diagram shows, not "diagram".
- **The visual adds no facts.** Every node, edge, label, and number in the picture is in the text. A visual that carries
  a fact the text lacks, or contradicts the text, is a defect in the visual: fix the picture, never the text to match
  it.

## Light and dark renders

- Ship two renders of each diagram: `<name>-light.<ext>` and `<name>-dark.<ext>`, and select between them with the
  platform's theme mechanism (`<picture>` with `prefers-color-scheme`, or the site generator's equivalent).
- **The dark source is generated from the light source**, by a script that maps the palette. It is ignored by git or
  marked generated, and nobody edits it by hand: a hand edit to the dark source is lost at the next generation and makes
  the two renders disagree.
- Commit the renders and their light source together. A changed source with stale renders is caught the same way as any
  generated artifact: regenerate, then fail on a diff.

## Changing a diagram

Change the text, then the source, then regenerate both renders — in that order, in one commit.
