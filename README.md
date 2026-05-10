\# Advanced Swing \& Grapple System - Complete Guide



\## Overview

Your project now features a highly advanced, fully realized physics-based grappling hook and swinging system! This system supports both static level-design anchors and dynamic point-and-shoot mechanics, alongside beautiful visual feedback and juicy game feel.



\---



\## 🎮 How to Play



\### 1. Static Swing Points (Level Anchors)

\- \*\*What they are:\*\* Pre-placed anchors (`SwingPoint.tscn`) in the level.

\- \*\*Visuals:\*\* They have a transparent green circle showing their exact grab radius. 

\- \*\*How to use:\*\* Walk into the green circle. A floating `"press P to grab"` text will appear above your head. Press \*\*P\*\* to attach your rope.

\- \*\*Level Design:\*\* The grab area is exactly tied to the `CollisionShape2D` of the SwingPoint. Scale the shape in the editor to make huge grab zones or tiny precision points!



\### 2. Dynamic Grappling Hook (Free Aim)

\- \*\*What it is:\*\* A web-shooter style mechanic.

\- \*\*How to use:\*\* Aim with your mouse cursor and \*\*Left-Click\*\*.

\- \*\*Mechanics:\*\* 

&#x20; - If you hit a wall/ceiling, the hook latches exactly where you shot.

&#x20; - If you shoot into the open sky, it travels to its max range (`grapple\_range`) and latches onto thin air, letting you swing anywhere!



\### 3. While Swinging

\- \*\*A / D (Left / Right):\*\* Steer your character and pump your swing to gain momentum. Your character will face the direction they are moving.

\- \*\*W / S (Up / Down):\*\* Climb up or slide down the rope.

\- \*\*Release:\*\* Press \*\*Jump\*\* or \*\*Left-Click\*\* again to snap the rope and launch yourself.



\### 4. Mid-Air Mechanics

\- \*\*Rolling:\*\* When you let go of a rope, your character performs a dynamic physics-based somersault (flip) in the air.

\- \*\*Bonus Air-Jump:\*\* Releasing a rope grants you exactly \*\*1 bonus mid-air jump\*\*. Use it to correct your landing or chain into another grapple! (Your normal double-jump resets when you touch the floor).



\---



\## 🎨 Visuals, UI, \& Game Feel



\- \*\*Realistic Bezier Ropes:\*\* Ropes no longer draw as stiff straight lines. When there is slack, they droop and sag realistically using a Bezier curve algorithm.

\- \*\*Speed Meter:\*\* A live UI element in the bottom-left corner tracks your real-time swinging speed in `m/s`.

\- \*\*Camera Shake:\*\* Grabbing a rope causes a directional camera punch and shake.

\- \*\*Impact Effects:\*\* Shooting a dynamic rope creates an expanding green ring effect when it hits a target.

\- \*\*Smart Prompts:\*\* The "Press P to grab" label uses a crisp, retro pixel-art font that hovers smoothly above your character.



\---



\## ⚙️ How to Configure \& Tweak



If you click on the \*\*Player\*\* node, the Inspector has clean, organized categories for everything:



\### 🏃 Movement \& Jumping

\- `speed` / `jump\_velocity` / `ground\_slide\_friction`



\### ⛓️ Swing Mechanics

\- `swing\_acceleration`: How fast you pump speed.

\- `swing\_max\_speed`: Terminal velocity while swinging.

\- `rope\_climb\_speed`: How fast you go up/down the rope.

\- `max\_rope\_length`: Hard limit on the rope.



\### 🎯 Grappling Hook

\- `grapple\_range`: How far the mouse-click hook shoots before grabbing thin air.



\### 🧶 Rope Appearance

\- `rope\_color`: Color of the drawn rope (Default: brownish-gold).

\- `rope\_width`: Thickness of the line.

\- `rope\_flexibility`: How heavily the rope sags when slack (higher = more droop).



\### 🤸 Rolling Animation

\- `max\_spin\_count`: How many times the player rotates when letting go of the rope.



\### 💥 Camera Shake

\- `rope\_grab\_shake\_intensity` \& `duration`: Tweak the screen impact.



\### ✨ Visual Effects

\- `grab\_effect\_scale` / `color` / `duration`: Customizes the expanding ring when the grappling hook connects.



\---



\## 🏗️ Technical Notes for Future Edits

\- The `\_physics\_process` in `character\_body\_2d.gd` is cleanly divided into a state machine:

&#x20; - `\_handle\_normal\_physics()` (running, jumping, gravity)

&#x20; - `\_handle\_swing\_physics()` (pendulum math, pumping)

&#x20; - `\_handle\_rope\_shooting()` (extending the rope line visually)

\- All UI elements (`SpeedMeterLabel`, `GrabIndicatorLabel`) are actual Godot Control Nodes inside the Player scene, not drawn text. You can visually edit their fonts and layouts inside `Player.tscn`!



