# StepOrb MCP Tools Reference (`docs/MCP_TOOLS.md`)

StepOrb ships a built-in **Model Context Protocol (MCP `2024-11-05`)** stdio server (`serverInfo.name = "steporb-mcp"`).

- **Command:** `/Applications/StepOrb.app/Contents/MacOS/steporb`
- **Arguments:** `["--mcp-stdio"]` (optional: `["--mcp-stdio", "--socket", "/custom/path.sock"]`)
- **Execution Modes:**
  1. **Live GUI Sync:** If a StepOrb GUI window is open, tool calls forward over `~/Library/Caches/StepOrb/steporb.sock` (override via `STEPORB_SOCKET`), updating the user's live 3D viewport in real time.
  2. **Headless Metal Fallback:** If no GUI window is open, StepOrb runs locally using bundled OpenCASCADE 8.0.2 and offscreen Metal GPU rendering.
- **License Gate:** Included in **StepOrb Pro** (permanently unlocked at $0 in Early Pilot release `v0.1.0-beta.1` — no expiry, no future fee).

---

## Shared Parameter Types

- **`part` selector:** Accepts a part name (`string`), a `PartId` (`integer`), or a `NodeId` (`integer`). If a numeric ID matches both a `PartId` and `NodeId`, `PartId` takes priority; disambiguate explicitly with `"part:<id>"` or `"node:<id>"`.
- **`vector`:** 3-element finite number array `[x, y, z]` (millimeters or direction vector).
- **`axis`:** `"x" | "y" | "z"`.
- **`color`:** Hex string `"#RRGGBB"`, normalized RGB array `[r, g, b]` (`0..1`), or `null` to restore original STEP color.
- **`entity`:** Object `{ "part": <part>, "kind": "face" | "edge" | "vertex" | "part", "index": <u32> }` (`index` must be `0` when `kind` is `"part"`).

---

## Tool Index (13 Tools)

| # | Tool | Purpose | Required Params |
| :--- | :--- | :--- | :--- |
| 1 | [`open_model`](#1-open_model) | Open a STEP assembly (optionally with an A/B baseline) | `path` |
| 2 | [`get_assembly_tree`](#2-get_assembly_tree) | List assembly hierarchy, visibility, and optional world AABBs | *(none)* |
| 3 | [`get_part_info`](#3-get_part_info) | Query world AABB, exact B-Rep volume, area, centroid, joints | `part` |
| 4 | [`list_part_features`](#4-list_part_features) | List B-Rep face indices, surface types, and analytic geometry | `part` |
| 5 | [`set_camera`](#5-set_camera) | Apply camera preset or explicit world eye/target/up | *(none)* |
| 6 | [`set_section`](#6-set_section) | Configure solid-capped planar or cylindrical axial wedge sectioning | `enabled` |
| 7 | [`set_part_state`](#7-set_part_state) | Set visibility, opacity, color override, pin lock, or translation | `part` **or** `parts` |
| 8 | [`set_explode`](#8-set_explode) | Set assembly explode factor (`0.0` to `1.0`) | `factor` |
| 9 | [`set_joint`](#9-set_joint) | Create, drive, or remove a revolute or slider joint | `part` |
| 10 | [`measure`](#10-measure) | Inspect 1 entity or measure exact min/center distance & angle between 2 | `entity_a` |
| 11 | [`capture_viewport`](#11-capture_viewport) | Render PNG screenshot (default `1280×800`) + optional MCP image | *(none)* |
| 12 | [`add_review_pin`](#12-add_review_pin) | Attach a 3D review annotation pin to a part/face/point | `part`, `comment` |
| 13 | [`get_review_context`](#13-get_review_context) | Export structured review state, pins, measurements & optional PNG | *(none)* |

---

## Detailed Schemas & Examples

### 1. `open_model`
Open a local `.step` / `.stp` file, optionally keeping the current camera or loading a baseline file for A/B comparison. Both `path` and `compare_baseline_path` must be **absolute paths**.

```json
{
  "type": "object",
  "required": ["path"],
  "additionalProperties": false,
  "properties": {
    "path": { "type": "string", "minLength": 1 },
    "keep_camera": { "type": "boolean" },
    "compare_baseline_path": { "type": "string", "minLength": 1 }
  }
}
```
**Example:**
```json
{ "path": "/Users/you/cad/gearbox_rev2.step", "compare_baseline_path": "/Users/you/cad/gearbox_rev1.step" }
```

### 2. `get_assembly_tree`
List assembly nodes, hierarchy relationships, visibility status, and optional world bounding boxes.

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "include_hidden": { "type": "boolean" },
    "include_bounds": { "type": "boolean" }
  }
}
```

### 3. `get_part_info`
Query a part's exact B-Rep properties: world AABB, volume, surface area, centroid, and attached joints.

```json
{
  "type": "object",
  "required": ["part"],
  "additionalProperties": false,
  "properties": {
    "part": { "oneOf": [{ "type": "string", "minLength": 1 }, { "type": "integer", "minimum": 0 }] }
  }
}
```
**Example:** `{ "part": "Housing_Top" }` or `{ "part": "part:3" }`.

### 4. `list_part_features`
Enumerate B-Rep face indices, surface types, and analytic parameters (e.g., cylinder axis & radius, plane normal).

```json
{
  "type": "object",
  "required": ["part"],
  "additionalProperties": false,
  "properties": {
    "part": { "oneOf": [{ "type": "string", "minLength": 1 }, { "type": "integer", "minimum": 0 }] },
    "surface_filter": {
      "type": "string",
      "enum": ["plane", "cylinder", "cone", "sphere", "torus", "bspline", "other"]
    }
  }
}
```
**Example:** `{ "part": "Shaft", "surface_filter": "cylinder" }`.

### 5. `set_camera`
Switch to a standard orthographic/isometric view preset or place the camera in world coordinates.

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "preset": { "type": "string", "enum": ["iso", "front", "back", "left", "right", "top", "bottom"] },
    "eye": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "target": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "up": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "fit": { "type": "boolean" }
  }
}
```

### 6. `set_section`
Enable or configure solid-capped cross-sectioning in **planar** or **cylindrical axial wedge** mode, with optional per-part exclusions.

- In **planar** mode (`mode: "planar"`), pass `axis` + `offset_mm` or explicit `origin` + `normal`. Set `flip: true` to reverse the kept half-space so the hatched solid cap faces the camera.
- In **axial** mode (`mode: "axial"`), pass `axis_origin`, `axis_dir`, `start_angle_deg`, and `sweep_angle_deg`.

```json
{
  "type": "object",
  "required": ["enabled"],
  "additionalProperties": false,
  "properties": {
    "enabled": { "type": "boolean" },
    "mode": { "type": "string", "enum": ["planar", "axial"] },
    "axis": { "type": "string", "enum": ["x", "y", "z"] },
    "offset_mm": { "type": "number" },
    "origin": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "normal": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "axis_origin": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "axis_dir": {
      "oneOf": [
        { "type": "string", "enum": ["x", "y", "z"] },
        { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } }
      ]
    },
    "start_angle_deg": { "type": "number" },
    "sweep_angle_deg": { "type": "number" },
    "flip": { "type": "boolean" },
    "exclude_parts": { "type": "array", "items": { "oneOf": [{ "type": "string" }, { "type": "integer" }] } }
  }
}
```
**Example (90° axial cutaway keeping the main shaft intact):**
```json
{
  "enabled": true,
  "mode": "axial",
  "axis_origin": [0, 0, 0],
  "axis_dir": "z",
  "start_angle_deg": 0,
  "sweep_angle_deg": 90,
  "exclude_parts": ["Main_Shaft"]
}
```

### 7. `set_part_state`
Update visibility, opacity, color override, lock (`pinned`), translation (`translate_mm`), or reset transform/appearance for one part (`part`) or a batch (`parts`). Specify **exactly one** of `part` or `parts`.

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "part": { "oneOf": [{ "type": "string", "minLength": 1 }, { "type": "integer", "minimum": 0 }] },
    "parts": { "type": "array", "minItems": 1, "items": { "oneOf": [{ "type": "string" }, { "type": "integer" }] } },
    "visible": { "type": "boolean" },
    "opacity": { "type": "number" },
    "color": { "oneOf": [{ "type": "string" }, { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } }, { "type": "null" }] },
    "pinned": { "type": "boolean" },
    "translate_mm": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "reset": { "type": "boolean" }
  }
}
```

### 8. `set_explode`
Set the assembly explode ratio (automatically clamped to `0.0..1.0`).

```json
{
  "type": "object",
  "required": ["factor"],
  "additionalProperties": false,
  "properties": {
    "factor": { "type": "number" }
  }
}
```

### 9. `set_joint`
Create, drive, or remove a kinematic joint on a part. `value` is in **degrees** for `revolute` and **millimeters** for `slider`. Passing `axis` or `origin` requires `kind` (unless `remove: true`).

```json
{
  "type": "object",
  "required": ["part"],
  "additionalProperties": false,
  "properties": {
    "part": { "oneOf": [{ "type": "string", "minLength": 1 }, { "type": "integer", "minimum": 0 }] },
    "kind": { "type": "string", "enum": ["revolute", "slider"] },
    "origin": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } },
    "axis": {
      "oneOf": [
        { "type": "string", "enum": ["x", "y", "z"] },
        { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } }
      ]
    },
    "value": { "type": "number" },
    "min_limit": { "type": "number" },
    "max_limit": { "type": "number" },
    "remove": { "type": "boolean" }
  }
}
```

### 10. `measure`
Inspect a single B-Rep entity or compute exact minimum distance, center-to-center distance, and angle between two entities (`entity_a` and `entity_b`). Dual-entity measurements stay pinned in the viewport by default unless `pin: false`.

```json
{
  "type": "object",
  "required": ["entity_a"],
  "additionalProperties": false,
  "properties": {
    "entity_a": {
      "type": "object",
      "required": ["part", "kind"],
      "additionalProperties": false,
      "properties": {
        "part": { "oneOf": [{ "type": "string" }, { "type": "integer" }] },
        "kind": { "type": "string", "enum": ["face", "edge", "vertex", "part"] },
        "index": { "type": "integer", "minimum": 0 }
      }
    },
    "entity_b": {
      "type": "object",
      "required": ["part", "kind"],
      "additionalProperties": false,
      "properties": {
        "part": { "oneOf": [{ "type": "string" }, { "type": "integer" }] },
        "kind": { "type": "string", "enum": ["face", "edge", "vertex", "part"] },
        "index": { "type": "integer", "minimum": 0 }
      }
    },
    "pin": { "type": "boolean" }
  }
}
```

### 11. `capture_viewport`
Render the current 3D viewport to a PNG file and/or return an inline MCP image (default `1280×800`, max `16,777,216` total pixels).

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "width": { "type": "integer", "minimum": 1, "maximum": 8192 },
    "height": { "type": "integer", "minimum": 1, "maximum": 8192 },
    "output_path": { "type": "string", "minLength": 1 },
    "include_base64": { "type": "boolean" }
  }
}
```

### 12. `add_review_pin`
Attach a 3D review annotation pin to a part, optionally anchored to a `face_id` or explicit `world_point`.

```json
{
  "type": "object",
  "required": ["part", "comment"],
  "additionalProperties": false,
  "properties": {
    "part": { "oneOf": [{ "type": "string", "minLength": 1 }, { "type": "integer", "minimum": 0 }] },
    "comment": { "type": "string", "minLength": 1 },
    "face_id": { "type": "integer", "minimum": 0 },
    "world_point": { "type": "array", "minItems": 3, "maxItems": 3, "items": { "type": "number" } }
  }
}
```

### 13. `get_review_context`
Export the current review state (active model, camera, sectioning, pinned measurements, review pins), optionally bundled with a rendered screenshot (`width * height <= 16,777,216`).

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "include_screenshot": { "type": "boolean" },
    "screenshot_path": { "type": "string", "minLength": 1 },
    "width": { "type": "integer", "minimum": 1, "maximum": 8192 },
    "height": { "type": "integer", "minimum": 1, "maximum": 8192 }
  }
}
```
