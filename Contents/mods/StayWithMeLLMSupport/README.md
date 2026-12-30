# Stay With Me - LLM Support (ZombieBuddy)

Optional LLM and TTS chat support for the Stay With Me companion. Requires ZombieBuddy and Stay With Me.

## Chat commands

When LLM chat is enabled (Mod Options → Stay With Me - LLM Support → "Enable LLM chat"), ordinary chat lines to the companion can also give her one simple command. She answers in character first; a hidden tag in the model's reply runs the existing Stay With Me command, and the tag is never shown or spoken. Enable/disable this with "Chat gives commands" (on by default).

| What you say (examples) | What she does |
|---|---|
| "Wait here." / "Follow me." / "Stop." / "Rest for a bit." / "Go home." | Movement and mode |
| "Sit down." / "Stand up." / "Go to sleep." / "Get up." | Poses |
| "Eat something." / "Have a smoke." / "Put things away." / "Fill the fuel can." / "Refuel the generator." | Actions |
| "Stay behind me." / "Stay close." / "Give me some space." / "Torch off." / "Torch auto." | Spacing and torch |
| "Guard me." / "Escort me." / "Fight aggressively." / "Stay back and back me up." / "Stay back." | Combat style |
| "Go exercise." / "Stop exercising." / "Take a shower." / "Take a bath." | Exercise, shower, bath (and "stop" variants) |
| "Treat your wounds." / "Treat my wounds." / "Stop treating." | Medical |
| "Use your gun." / "Don't use guns." / "Conserve ammo." / "Only shoot in emergencies." / "Use melee / don't use melee." / "Reload when idle." / "Take care of magazines." | Gun policy (and "off" variants) |
| "Get out of the car." / "Lock the car." / "Unlock the car." | Car |

What it does not do: teleport, chores/debug commands, status queries, relationship/affection changes, item-name, coordinate or numeric commands. Questions ("Can you exercise now?") get an in-character answer and do not start anything.

Cooldowns stay in force: shower, bath and exercise have their usual cooldowns, and eating and smoking have theirs. When an action is not available yet she says so in character (and the command is refused), and the awareness block tells her which actions are on cooldown. Other refusals (no food, no cigarettes, no shower or bath nearby, busy, zombies close) also get a spoken line.

Chat lines from anyone other than the player character never run a command.
