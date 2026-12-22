Config = {}

-- ── Super Admins ──────────────────────────────────────────────
-- Add your license key here — type /pslicense in game (works without a role)
-- and copy it from chat or the F8 console.
Config.SuperAdmins = {
    -- 'license:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx',
}

-- Players with this ace are Super Admin too (same ace as every Baasha script).
-- server.cfg:  add_ace group.admin baasha.admin allow
-- Set to '' to turn this off.
Config.AdminAce = 'baasha.admin'

-- ── Open the editor ───────────────────────────────────────────
-- Chat command that opens/closes the editor (without the /).
Config.Command = 'photoslider'
-- Key that opens the editor. '' = no key (no clash with other scripts).
-- Players can still set their own key in: Settings > Key Bindings > FiveM.
-- Example: Config.OpenKey = 'F7'
Config.OpenKey = ''

-- ── Screen Settings ───────────────────────────────────────────
Config.ScreenWidth    = 1920
Config.ScreenHeight   = 1080

-- ── Role Definitions ──────────────────────────────────────────
Config.Roles = {
    superadmin = { level=4, label='Super Admin', color='#f59e0b' },
    admin      = { level=3, label='Admin',       color='#3b82f6' },
    moderator  = { level=2, label='Moderator',   color='#8b5cf6' },
    viewer     = { level=1, label='Viewer',      color='#6b7280' },
}

Config.Permissions = {
    canSpawn        = { 'superadmin', 'admin', 'moderator' },
    canEditOwn      = { 'superadmin', 'admin', 'moderator' },
    canEditOthers   = { 'superadmin', 'admin' },
    canDeleteOwn    = { 'superadmin', 'admin', 'moderator' },
    canDeleteOthers = { 'superadmin', 'admin' },
    canManageRoles  = { 'superadmin' },
}
