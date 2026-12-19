# CEGame-Bench: Arrow Escape on ZARVAN

Public task: [`unity.arrow_escape_reconstruction.v2`](https://github.com/ZexDong/CEGame) from CEGame-Bench. This fixture implements the public task contract in a Flutter shell using the current local `zarvan_core` and `zarvan_flutter` packages. It does not execute the benchmark's Unity-only runner.

## Run the ZARVAN task checks

From this directory, resolve the local path dependencies and run:

```sh
flutter pub get
flutter test --reporter expanded
flutter build web --release
```

The tests exercise the nine published gameplay trajectories: input boundaries, canonical success, cardinal motion, blocked failure, budget terminal states, the prerequisite chain, AND prerequisites, restart during motion, and Hint stability. They are an engine-side port of the public task checks; they are not an official CEGame score or an official evaluator run.

The released benchmark has no published Arrow Escape task score for Unity, Godot, or Unreal, and its official evaluator is Unity-specific. The study publishes per-engine averages across different ten-task tracks. Those aggregate means cannot be used as same-task comparison values for this one ZARVAN run.

Known task gap: the supplied key/lock badge images are not included in this fixture, so the game uses readable text badges. The game behavior is tested; supplied-asset compliance is not.
