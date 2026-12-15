# The Red Book

A guild companion for **WoW: Forever** (interface 16001): a live-synced guild journal, a chat window that replaces Blizzard's, roster and recruitment tools, DKP and raid planning, a guild bank "stash" with gifts and drives, crafters and recipe lookups, polls and calendars, leaderboards, and the Vortex button ring.

## Install
Download the latest release, unzip the `RedBook` folder into `Interface\AddOns`, and restart the game. Updates need only `/reload` unless the release notes say a full restart is needed.

## Open it
- `/redbook` or `/rbook` opens the book (the J key opens it too; turn that off in Settings).
- `/rbboard` Leaderboards, `/rbrecruit` recruitment, `/rbfriend` add a friend, `/rbcongrats` a sample level-up card.
- `/rbdiag` prints a diagnostics report to paste when you ask for help. `/rbtour` checks every window.

## Privacy and safety
- Nothing is posted to guild chat or sent to anyone without your click.
- Guild features talk to guildmates who also run the addon, through a private addon channel. Statistics sharing for Leaderboards is on by default and can be turned off in Settings.
- The addon never calls protected game functions. Where the game refuses an addon (guild invites, ranks, notes), it opens the game's own window or a one-click helper instead.

## Support
Open an issue on this repository. Please include the output of `/rbdiag` and any error text.

## Licence
MIT licensed code (see `LICENSE`). Developed with AI assistance. The banner and logo are AI-generated art. World of Warcraft is a trademark of Blizzard Entertainment; this is a fan addon, not affiliated with Blizzard.
