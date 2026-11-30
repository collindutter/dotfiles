// Run with osascript -l JavaScript in the desktop user's session.
ObjC.import('AppKit');

const hour = new Date().getHours();
const file = hour >= 7 && hour < 19 ? 'paper-edge.png' : 'paper-edge-dark.png';
const path = ObjC.unwrap($.NSHomeDirectory()) + '/.config/wallpapers/' + file;
const url = $.NSURL.fileURLWithPath(path);
const workspace = $.NSWorkspace.sharedWorkspace;
const screens = $.NSScreen.screens;
if (!screens.count) throw new Error('No active displays');
for (let i = 0; i < screens.count; i++) {
    const screen = screens.objectAtIndex(i);
    const error = Ref();
    if (!workspace.setDesktopImageURLForScreenOptionsError(url, screen, $({}), error)) {
        throw new Error(ObjC.unwrap(error[0].localizedDescription));
    }
}
