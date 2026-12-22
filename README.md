# Baasha PhotoSlider

Photo slideshow billboards you place in the world with an in-game editor.
Standalone: works on ESX, QBCore and Qbox (no framework needed).

By Baasha Bhai Studio.

## Install

1. Put the `baasha_photoslider` folder in your resources.
2. In `server.cfg`:
   ```
   ensure baasha_photoslider
   add_ace group.admin baasha.admin allow
   ```
3. Run `refresh` and then `ensure baasha_photoslider` in the console.

## Who can use it

- Anyone with the `baasha.admin` ace is **Super Admin**.
- Or put a license in `Config.SuperAdmins` (`config.lua`). Type `/pslicense` in game to see yours.
- Super Admins hand out roles (Admin, Moderator, Viewer) in the editor's 👥 tab.

| Role        | Spawn / edit own | Edit / delete others | Manage roles |
|-------------|------------------|----------------------|--------------|
| Super Admin | yes              | yes                  | yes          |
| Admin       | yes              | yes                  | no           |
| Moderator   | yes              | no                   | no           |
| Viewer      | no (can look)    | no                   | no           |

## Use

- `/photoslider` opens the editor; `ESC` closes it.
- No key by default, so it never clashes with other scripts. Choose one:
  - server-wide default: `Config.OpenKey = 'F7'` in `config.lua`, or
  - each player: Settings > Key Bindings > FiveM > "Baasha PhotoSlider".
- Command name clashes with another script? Change `Config.Command`.
- **Screens** tab: ➕ spawns a screen 5 m in front of you.
- **Edit** tab: move, rotate (Flip turns it 180°), scale, then 💾 Save.
- **Photos** tab: pick which images the screen shows and the slide time.
- **Settings** tab: name, category and how far away the screen is visible.

## Your own pictures

Drop images in `html/images/`:
- `photo1.png` … `photo200.png` (also .jpg/.jpeg/.webp) are found automatically.
- Any other name: add it on its own line in `html/images/list.txt`.

Then restart the resource. 1920x1080 images look best.

Screens are saved in `screens.json` and roles in `roles.json` (keep these when you update).


## More from Baasha Studio

- Website and more free scripts: https://www.baashabhai.com
- Custom scripts, maps and full FiveM servers: https://www.baashabhai.com/custom-builds
- Discord (support): https://discord.gg/WNQPjS4Hct
