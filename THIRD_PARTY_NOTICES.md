# Third-party notices

FS25 Companion is licensed under the GNU General Public License v3.0
([LICENSE](LICENSE)). These parts come from others and keep their own
licences.

## Bundled with the dashboard

- **Leaflet** (`web/vendor/leaflet/`): BSD-2-Clause, see
  `web/vendor/leaflet/LICENSE`.
- **Archivo** font (`web/vendor/fonts/`): SIL Open Font License 1.1, see
  `web/vendor/fonts/OFL.txt`.
- **B612** and **B612 Mono** fonts (`web/vendor/fonts/`, the experimental
  theme's): SIL Open Font License 1.1, see `web/vendor/fonts/OFL-B612.txt`.

## Credited

The project's first mod (`mod/CompanionTelemetry.lua`, in the initial
scaffold, replaced by the current `mod/src` in commit `cf85b74`) was derived
in part from two MIT-licensed telemetry mods. Their notices are kept here:

- **FarmingSimulatorTelemetry**
  (https://github.com/Marciel032/FarmingSimulatorTelemetry):
  Copyright (c) 2022 Marciel Grützmann
- **LS25_FSTelemetry**
  (https://github.com/upsidedownLS13/LS25_FSTelemetry):
  Copyright (c) 2024 upsidedownLS13

> Permission is hereby granted, free of charge, to any person obtaining a
> copy of this software and associated documentation files (the
> "Software"), to deal in the Software without restriction, including
> without limitation the rights to use, copy, modify, merge, publish,
> distribute, sublicense, and/or sell copies of the Software, and to permit
> persons to whom the Software is furnished to do so, subject to the
> following conditions:
>
> The above copyright notice and this permission notice shall be included
> in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
> OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
> MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN
> NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
> DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
> OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
> USE OR OTHER DEALINGS IN THE SOFTWARE.

## Not included

Farming Simulator 25 and its Lua are GIANTS Software's. The mod only calls
the game's API; none of the game's own files are in this repository.
