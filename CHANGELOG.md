# Changelog

## 1.60.1
- First release for WoW: Forever (Interface 16001).
- Range Indicator, Dead Zone Timer, Pet Threat, Mob Immunity Tracker and Mana Tracker modules, each with its own options page and on/off switch.
- Fix: range indicator and dead zone timer no longer report melee range when the target is farther away. Melee range checks that answer "in range" at distance are now detected and ignored, and Auto Shot being in range always wins over melee.
- New: `/hs rangecheck` prints the raw range checks for your target.
