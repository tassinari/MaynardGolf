# Resource preparation

These tools maintain resources checked into the app. Build/test/release automation
lives in `scripts/`; temporary processing belongs in `build/scratch/`.

| Tool | Input | Maintained output |
|---|---|---|
| `cut-course-map.py` | Local course master, camera configuration | `MaynardGolf/CourseImagery/` |
| `frame-hole-cameras.py` | Course points and camera configuration | `tools/course-cameras.json` |
| `paste-hole-art.py` | Course master and an edited hole portrait | A new course master (local only) |
| `make-course-directory.py` | Pinned OpenGolf release | Bundled course directory |
| `make-gpx.py` | `MaynardGolf/MaynardGC.json` | `Simulation/` |

See [course imagery instructions](../MaynardGolf/CourseImagery/README.md),
[course directory instructions](README-course-directory.md), and
[simulation instructions](../Simulation/README.md).
Artwork dependencies are in `requirements.txt`; the build scripts use standard-library Python.

Store large artwork originals under ignored `local/artwork/` and back them up separately.
Retain approved app-ready assets in Git so builds do not require the original masters.
Historical `local/artwork/course-extension-v2/fill.py` is an archived experiment with
external Downloads-folder dependencies, not a supported tool.
