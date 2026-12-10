# External stores — changing data outside git

A store outside version control — a connected device, an application's sync folder, a cloud drive, a database — has no
history to restore from. Treat every change to one as irreversible until a backup proves otherwise.

## Before the first change

- **Back up first.** Copy what you are about to touch to a dated location outside the store, and confirm the copy exists
  and has the expected size and count before changing anything.
- **Close the owning application.** Mutate a store only while the application that syncs or indexes it is closed. A
  running sync client can overwrite your change, propagate a half-written file, or record a deletion everywhere.

## Moving and deleting

- **Archive, verify, then remove.** To move data out of a store, copy it to the destination, verify the copy is
  byte-identical (checksums, not sizes or names), and only then remove the original.
- **Prefer a holding folder to a delete.** Move what you would delete into a dated holding folder
  (`_holding/2026-01-15/`) and leave it there until the owner confirms. Empty the holding folder as a separate, approved
  step.
- **Never delete in bulk by pattern.** List what a pattern matches, show the list, and act on the approved list.

## Procedures not yet proven

Keep a "not yet tested — run attended" list for each store: every procedure that has not completed successfully at least
once with the owner watching. A procedure on that list runs only attended, never from a schedule or an unattended
session, and leaves the list only after an attended run succeeds.
