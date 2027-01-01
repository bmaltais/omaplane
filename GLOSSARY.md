# Glossary

- **Plane**: the one endless ground on which apps are laid out. An app can float above it; there are no layers.
- **Camera**: the viewpoint onto the plane. It pans, zooms and tilts; the window shows what it sees.
- **Resting view**: the still, straight-on view in which work is done.
- **View profile**: a named set of view settings (tilt, travel, dock, how an app is opened). It changes how the plane is seen, never where apps are.
- **Dock**: the row of apps fixed to the bottom of the screen, not part of the plane; choosing one goes to that app.
- **HUD**: what is held to the window over the plane, not part of it: a list of components (the dock, the map, the clock), each
  with a place (one of eight), when it shows and a size.
- **Bar**: a pane held to an edge of the screen with **pieces** in a row (the apps, words, a key): a dock, a tab, a
  taskbar. It is a file of a theme (`looks/bars/`), which a look names; its id (`dock`) keys a person's settings.
- **Sign** (of another program): what a program puts in the "system tray" (a chat, a sync, a VPN), shown by a bar's
  `signs` piece. The desk is its host, never its watcher. (In a bar file a key's `sign` is the drawing on it.)
- **Map**: the small model of the plane in the HUD; its frame is the view, and dragging it moves the view.
- **Stepping into** a thing: the camera goes to it until it fills the window and the desk gives way; what is
  held to the window then is its app's **panes**, components of the HUD.
- **Element**: one interface part, described by what it is: its role, place, size, state, value, label and what it sits on. It never says how it looks.
- **Surface**: a face of an app that elements sit on, level or leaning. Elements lie square on it.
- **Role**: what an element is for (key, dial, slider, field), whatever it is made of.
- **Part**: one solid piece of a role's body; a slider has three (groove, fill, knob).
- **Accent**: the colour the user chooses to mark the primary action and what is on. It is the same in every material set.
- **Material set**: a coherent look, such as neumorphism, that gives every role and state its body: shape, height, material and movement.
- **Slab**: the solid body on the plane that carries a hosted app's picture.
- **Hosted app**: an ordinary Linux app shown on the plane.
- **Painted app**: a hosted app that sends only its picture, so its controls have no real depth.
- **Relief app**: a hosted app adapted to also describe its parts (place, role, state), so that the engine can give them real height and material.
- **Native app**: an app made for the engine, built entirely of elements.
