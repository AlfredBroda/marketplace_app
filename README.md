# BeamNG.drive Marketplace Mod

This mod adds a **Vehicle Marketplace** app for Career mode in **BeamNG.drive**. The **Selling** tab shows offers for your listed vehicles and lets you accept or decline them. The **Buying** tab shows private seller listings ordered by asking price, lowest first, and lets you set a route or take a taxi to inspect a vehicle. Create listings and purchase vehicles through the in-game marketplace.

Click the available or listed count in the app header to open the corresponding tab.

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
Offer deadlines use real time, so countdowns continue while the simulation is paused.
The Buying tab reads the current vehicle-shopping inventory and refreshes the display every 30 seconds. If no private-seller listings are available, the app asks the game's vehicle-shopping module to update its inventory; opening the in-game marketplace also refreshes it. Vehicle generation remains game-owned.
Listings that become unavailable remain visible and disabled until the next successful refresh.
After setting a route, the button shows **Waiting** while that vehicle's inspection is active. The app tracks the game's inspection marker and re-enables the button when the inspection ends or another vehicle is selected.
Taxi fares are estimates; the game calculates the final fare when the taxi takes you to the vehicle. Moving before arrival can change the price.

## Troubleshooting

- If accepting an offer reports an error, the game may have partially processed the sale. Check your inventory and balance before retrying, then use **Refresh** to reload the app.
- Ensure the mod ZIP is placed directly inside the `mods` folder, not inside an extracted subfolder.
- Remove older copies of the mod to avoid conflicts.
- Check the BeamNG.drive mod manager for loading or dependency errors.
- Verify BeamNG.drive integrity through Steam or your game launcher if the issue persists.
