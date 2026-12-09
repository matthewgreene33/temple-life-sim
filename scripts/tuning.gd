class_name Tuning
## Shared tuning constants, so parallel features agree on one value.

## Max events kept in the in-memory feed.
const FEED_CAP := 3000

## A Season runs this many days before the Great Bell (season.gd rolls within it).
## Weather/ritual systems should read these instead of assuming their own length.
const SEASON_DAYS_MIN := 6
const SEASON_DAYS_MAX := 9

## One in-game day lasts this many real minutes at 1x speed.
const DAY_REAL_MINUTES := 45.0
## Game minutes per real second at 1x (1440 game minutes per day).
const GAME_MIN_PER_SEC := 1440.0 / (DAY_REAL_MINUTES * 60.0)
