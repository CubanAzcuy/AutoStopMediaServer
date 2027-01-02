/// Whether Back from the content goes up to the tab tray first: in the TV style, for whoever moves
/// with keys (a remote, or a keyboard that was used after the last touch), when there are tabs and
/// the focus isn't in the tray already. A finger's Back leaves at once.
func backGoesToTray(remote: Bool, keysUsed: Bool, phone: Bool, homeOnly: Bool, trayHasFocus: Bool)
    -> Bool
{
    (remote || keysUsed) && !phone && !homeOnly && !trayHasFocus
}
