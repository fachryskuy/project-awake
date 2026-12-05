# project-awake
A game project for a competition

## Adding a level

Each level is a `LevelDefinition` script. The registered levels are listed in
`LEVEL_DEFINITIONS` near the top of `Script/main.gd`.

1. Copy `Script/dialogue_episode_02.gd` to a new file, such as
   `Script/dialogue_episode_03.gd`.
2. Change its level name, character art, portrait, and `LINES`.
3. Add the new script to `LEVEL_DEFINITIONS` in `Script/main.gd`. The order in
   this list is the order in which the levels play.
4. Put the full-room character art and square portrait in `assets/character/`,
   then update the two `preload()` paths in the level script.

Dialogue lines use a speaker and one or more text segments:

```gdscript
{
	"speaker": "Anna",
	"segments": [{"text": "Your dialogue goes here.", "speed": 8.0}],
}
```

For a line where the player must type a response, use:

```gdscript
{
	"speaker": "Kamu",
	"player_input": true,
	"segments": [{"text": "the expected response"}],
}
```

The level is saved as complete only after its dialogue finishes and the stomach
reaches 100%. The checkpoint then advances to the next registered level. If the
player quits or loses before completing a level, Continue starts that same level
again from its beginning; in-progress stomach and dialogue state are not saved.
