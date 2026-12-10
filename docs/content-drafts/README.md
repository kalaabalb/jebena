# Content drafts

Not bundled in the app. Files here wait for a code change.

- `spy_more_categories_{am,en}.json`: eight more Spy categories (places, household, jobs,
  sports, nature, transport, clothes, music) with a `labels` map. Move them into
  `assets/content/spy/` once the Spy loader reads category names from `labels` (falling back
  to the `spy.categoryName.<key>` localization key). Amharic and English lists are in the same order.
