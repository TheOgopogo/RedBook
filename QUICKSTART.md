# Red Book - Quick Start Guide

## Opening the Addon

```
/rb
```

This command opens/closes The Red Book HUD. The minimap button also works.

## Main Tabs (Top Navigation)

The top of the window has 6 main tabs:

| Tab | Purpose | Default View |
|-----|---------|--------------|
| **Chronicles** | Guild history, achievements, notes | Dashboard (All Entries) |
| **Campfire Chat** | Guild chat and member polls | Guild Chat |
| **Roster** | Member directory and professions | Guild Roster |
| **Treasure** | DKP, loot audit, standings | DKP Standings |
| **Bank** | Guild bank and item requests | Guild Stash |
| **Officers Notes** | (Rank-gated) Raid planning, DKP mgmt | Officer Notes |

## Chronicles Tab - Dashboard

When you first open Red Book, you'll see the **Hall of Chronicles** dashboard.

### Dashboard Layout (2x2 Cards)

#### By The Fire (Top Left)
Shows online guild members right now:
- Member name in class color (gold = Paladin, yellow = Rogue, etc.)
- Guild rank prefix
- Current zone (e.g., "Ironforge", "Blackrock Spire")
- Up to 7 members shown; click sidebar filters to see more in chronicle view

**How to use:** Hover to see who's online and where they are. Use for quick social check.

#### Notice Board & Polls (Top Right)
Displays latest guild notices and active votes:
- Recent guild notes (officer messages, announcements)
- Active poll question and vote count
- Up to 7 items shown; click sidebar to see full list

**How to use:** Check guild messages and vote on decisions.

#### Groups & Dungeons (Bottom Left)
Recent dungeon runs and quest groups:
- Dungeon name and raid size
- When the run completed
- Loot drops from that group

**How to use:** See what your guild is running. Plan your own group!

#### Recent Chronicles (Bottom Right)
Newest 7 guild events:
- Timestamps (server time)
- Event descriptions (achievements, kudos, notes, loot, bosses)
- Quick reference to what happened

**How to use:** Catch up on what you missed. Click categories in left sidebar for filtering.

## Left Sidebar - Navigation

The left sidebar has 2-5 filters depending on your current tab:

### Chronicles Filters
- **All Entries** → Dashboard (home screen)
- **Recent** → Last 15 chronicle entries
- **Important Loot** → Loot drops and wins
- **Boss Kills** → Raid bosses and dungeon bosses
- **Dungeon Clears** → Group dungeons completed
- **Guild & Notes** → Kudos, memories, roster changes

### Roster Filters
- **Guild Roster** → Member directory (search, sort, invite)
- **Guild Info** → Guild description, perks, treasury
- **Member Folders** → Chronicle entries by person
- **Crafters** → Profession scan and recipe lookup
- **Guild Calendar** → (For future events)

### Treasure Filters
- **DKP Standings** → Member balance sheet
- **Audit Trail** → Change log (officer history)
- **Loot Claims** → Claims and awards

### Campfire Filters
- **Guild Channels** → Official guild chats
- **Guild Polls** → Active votes and results

## Common Tasks

### Find a Crafter

1. Click **Roster** tab
2. Click **Crafters** in left sidebar
3. Search for recipe name (e.g., "Robe of the Void")
4. See which members know it
5. Click member to contact

### Check Your DKP Balance

1. Click **Treasure** tab (default: DKP Standings)
2. Find yourself in the list (sorted by balance)
3. See columns: Name | Rank | DKP | Earned | Spent
4. Total shows your current point balance

### View Member Profile

1. Click **Roster** tab
2. Click **Guild Roster** in sidebar
3. Find member in list (search if needed)
4. Click the row
5. See: rank, level, zone, notes, professions, DKP, kudos, recent activity
6. Right-click for menu: Whisper, Inspect, View Professions, etc.

### Post Guild Notice

(Requires officer rank)

1. Click **Chronicles** tab
2. Use the addon command `/rb remind YOUR_MESSAGE` or use Blizzard guild interface
3. Notice appears on Notice Board card next time guild members log in

### Vote on Guild Poll

1. See active poll on Notice Board card
2. Click the poll in the notification that appears
3. Select your choice
4. Vote syncs to all online members

### Add a DKP Entry

(Requires DKP officer permissions)

1. Click **Treasure** tab
2. Click member name to open details
3. Click **+/- DKP** button
4. Enter amount and reason
5. Click Save & Sync
6. Everyone sees the change in audit log

## Tips & Tricks

### Keyboard Shortcuts
- `/rb` - Toggle addon on/off
- In edit boxes: `Escape` - Close without saving
- Sidebar: Click any filter to jump to that view

### Search Tips
- **Roster search:** Works on name, rank, and zone
- **Crafter search:** Searches recipe names (not members)
- **Chronicle filters:** Pre-filter by category, then search text in left rail

### Mobile Friendly
- **Resize:** Drag bottom-right corner (resize grip)
- **Move:** Drag the top bar to reposition
- **State saved:** Window position, size, and scroll positions persist

### Right-Click Menus
- **Member rows:** Right-click to open context menu (whisper, inspect, see professions, view DKP, give kudos)
- **Card titles:** Some titles might be clickable (expandable in future versions)

## Troubleshooting

### Dashboard not showing

**Solution:** Make sure you're on Chronicles tab AND "All Entries" is selected in left sidebar. The dashboard only appears in that combination.

### No online members showing

**Solution:** This means no guild members are online right now. Check back later or switch to "Guild Roster" to see all members offline/online.

### Craft search not working

**Solution:** Professions are scanned when you open the profession UI. Open your profession window first (Blacksmithing, Tailoring, etc.), wait for scan to complete, then try searching again.

### Missing DKP balance

**Solution:** You need a DKP officer to set up your balance. Check the Audit Trail to see if you've received any DKP entries.

### Lag when scrolling

**Solution:** This is normal for large guilds (500+). Try:
1. Enable "Online Only" filter in Roster
2. Close other addons temporarily
3. Update your graphics settings

## Next Steps

1. **Join Campfire Chat** - Click Campfire tab, then a guild channel
2. **Browse Crafters** - See what your guild can make
3. **Review Member Professions** - Hover over member rows to see professions
4. **Check DKP History** - Understand the loot system
5. **Participate in Polls** - Vote on guild decisions

---

**Need Help?**

Check these files in the addon folder:
- `_old_docs/IMPLEMENTATION_SUMMARY.md` - Technical details
- `RedBook_AI_Handoff.md` - Architecture & constraints
- `CHANGELOG.md` - What's new

For bugs: Check console with `/console set scriptErrors 1`
