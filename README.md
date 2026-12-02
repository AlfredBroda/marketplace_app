# BeamNG.drive Marketplace Mod

This mod adds a **Vehicle Marketplace** app for Career mode in **BeamNG.drive**. It shows offers for vehicles already listed in the game's Career marketplace and lets you accept or decline those offers from the app. It uses BeamNG's Lua API to read the listings and call the game's native offer actions. Create and manage listings through the in-game marketplace computer; this app does not create listings, it lets you react to offers on the go, withoiut returning to the garage computer each time a favourable offer appears.

## Installation

1. Download the latest release or archive of this repository.
2. Do not extract the main ZIP file.
3. Copy the downloaded ZIP file into your BeamNG.drive mods folder:
   - **Windows (including Steam):** In the BeamNG.drive Launcher, select **Manage User Folder → Open in Explorer**, then open the `mods` folder. See the [official user folder guide](https://documentation.beamng.com/support/userfolder/) for details.
   - **Linux:** `~/.local/share/BeamNG.drive/mods`
4. Start BeamNG.drive.
5. Open the in-game **Mod Manager** and enable `Marketplace Mod` if it is not enabled automatically.
6. Restart the game if prompted, then add **Vehicle Marketplace** from the in-game Apps menu while in Career mode.

## BeamNG.drive Compatibility

This mod was written for **BeamNG.drive version 0.40.6**. Other game versions may change the Lua API or UI behavior this mod relies on.

Offer countdowns use the game's offer creation time and lifetime; offers without a creation time do not show a countdown.

## Troubleshooting

- If accepting an offer reports an error, the game may have partially processed the sale. Check your inventory and balance before retrying, then use **Refresh** to reload the app.
- Ensure the mod ZIP is placed directly inside the `mods` folder, not inside an extracted subfolder.
- Remove older copies of the mod to avoid conflicts.
- Check the BeamNG.drive mod manager for loading or dependency errors.
- Verify BeamNG.drive integrity through Steam or your game launcher if the issue persists.
