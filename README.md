# 🕸️ Advanced Swing & Grapple System

> A highly advanced, fully realized physics-based grappling hook and swinging system. 

This system supports both static level-design anchors and dynamic point-and-shoot mechanics, designed with responsive visual feedback and juicy game feel out of the box.

---

## ✨ Features

- **Dual-Mode Grappling:** Seamlessly switch between level-placed static anchors and a free-aim dynamic hook.
- **Realistic Bezier Ropes:** Ropes droop and sag realistically using a Bezier curve algorithm when there is slack.
- **Mid-Air Acrobatics:** Physics-based somersaults upon release and a calculated bonus mid-air jump for precise landing corrections.
- **Juicy Visuals & Game Feel:** Features directional camera shake on impact, expanding ring effects, and live speed-tracking UI.
- **Smart UI:** Retro pixel-art prompts hover smoothly over the player for context-sensitive actions.

---

## 🎮 Controls & Mechanics

### Core Inputs
| Action | Input | Description |
| :--- | :--- | :--- |
| **Dynamic Grapple** | <kbd>Left-Click</kbd> | Shoot a web-shooter style hook at your mouse cursor. |
| **Grab Anchor** | <kbd>P</kbd> | Attach to a static `SwingPoint` when inside its green grab radius. |
| **Swing / Pump** | <kbd>A</kbd> / <kbd>D</kbd> | Steer left/right and pump your swing to gain momentum. |
| **Climb Rope** | <kbd>W</kbd> / <kbd>S</kbd> | Climb up or slide down the attached rope. |
| **Release** | <kbd>Space</kbd> or <kbd>Left-Click</kbd> | Snap the rope and launch yourself. |

### Mechanic Details

*   **Static Swing Points (`SwingPoint.tscn`):** Pre-placed anchors. Walk into the green radius and press <kbd>P</kbd> when prompted. The grab area scales exactly with the `CollisionShape2D`, allowing for massive grab zones or tiny precision points.
*   **Dynamic Grappling:** Hits on walls/ceilings latch instantly. If shot into the open sky, the hook travels to its max `grapple_range` and latches onto thin air, allowing you to swing from anywhere.
*   **Mid-Air Mechanics:** Releasing a rope triggers a dynamic physics-based flip. You are granted exactly **1 bonus mid-air jump** after releasing to chain grapples or correct your landing (normal double-jumps reset upon touching the floor).

---

## ⚙️ Configuration & Tweaking

The system is highly customizable. Select the **Player** node and adjust the following parameters directly in the Inspector:

### 🏃 Movement & Jumping
| Property | Description |
| :--- | :--- |
| `speed` | Base movement speed. |
| `jump_velocity` | Initial jump strength. |
| `ground_slide_friction`| How quickly the player comes to a halt on the ground. |

### ⛓️ Swing & Grapple Mechanics
| Property | Description |
| :--- | :--- |
| `swing_acceleration` | How fast you pump speed while swinging. |
| `swing_max_speed` | Terminal velocity during a swing. |
| `rope_climb_speed` | Speed of moving up/down the rope. |
| `max_rope_length` | Hard physical limit on the rope's length. |
| `grapple_range` | Maximum distance the free-aim hook will travel before grabbing thin air. |

### 🎨 Visuals & Appearance
| Property | Description |
| :--- | :--- |
| `rope_color` | Color of the drawn rope line (Default: brownish-gold). |
| `rope_width` | Thickness of the rope line. |
| `rope_flexibility` | How heavily the rope sags when slack (higher = more droop). |
| `grab_effect_scale` | Size of the expanding ring when the hook connects. |
| `grab_effect_color` | Color of the connection effect. |
| `grab_effect_duration`| How long the connection effect lasts. |

### 🎥 Camera & Animation
| Property | Description |
| :--- | :--- |
| `max_spin_count` | Number of rotations the player performs when letting go of the rope. |
| `rope_grab_shake_intensity` | Strength of the screen impact when latching. |
| `rope_grab_shake_duration` | Length of the camera shake. |

---

## 🏗️ Technical Notes

### Physics State Machine
The `_physics_process` within `character_body_2d.gd` is cleanly divided into a modular state machine for easy expansion:
- `_handle_normal_physics()`: Manages standard running, jumping, and gravity.
- `_handle_swing_physics()`: Calculates pendulum math and swing pumping.
- `_handle_rope_shooting()`: Manages the visual extension of the rope line.

### UI Integration
All HUD elements (such as `SpeedMeterLabel` tracking your speed in `m/s`, and `GrabIndicatorLabel`) are native Control Nodes inside the `Player.tscn`. Fonts, layouts, and anchoring can be visually edited directly in the scene!
