# PixelLab API notes

Researched Dec 13, 2026, from the live OpenAPI spec (saved in `tools/pixellab/openapi_v2.json`). Re-download it with `curl https://api.pixellab.ai/v2/openapi.json` if an endpoint misbehaves.

## Basics

- Base URL: `https://api.pixellab.ai/v2` (v1 still exists, but the official Python SDK targets v1 and is behind; use v2).
- Auth: `Authorization: Bearer <token>`. Our token is in the env var `PIXELLAB_API_TOKEN` (the SDK expects `PIXELLAB_SECRET`, which we don't use).
- Images in and out are `{"type": "base64", "base64": "<png data>", "format": "png"}`.
- Most responses carry `usage: {"type": "usd", "usd": ...}`.
- `GET /balance` is free: it returns `credits.usd` and `subscription` (plan, generations left of total). On Dec 13 the account was on Tier 1 with about 785 of 2,000 generations left.
- Async endpoints return `background_job_id`. Poll `GET /background-jobs/{id}` until `status` is `completed` (the result is in `last_response`) or `failed`.

## Endpoints that fit this game

| Need | Endpoint | Sync? | Notes |
| --- | --- | --- | --- |
| Enemy, hive or flower sprite | `POST /create-image-pixflux` | yes | 16–400 px per side; `no_background`; style hints below; `seed` for repeatability; `color_image` forces a palette |
| Sprite matching a style reference | `POST /create-image-bitforge` | yes | Adds `style_image` and `style_strength` (0–100), plus inpainting through `inpainting_image` and `mask_image` |
| Walk or fly cycle | `POST /animate-with-text-v3` | job | `first_frame` (≤256 px), `action` ("flying"), `frame_count` 4–16 (even) |
| 8 facing directions | `POST /generate-8-rotations-v3`, `POST /rotate` | — | For enemies that turn at path bends; top-down bugs can also just be rotated in-engine |
| Characters with stored animations | `POST /create-character-v3`, `/characters/animations`, `GET /characters/{id}/spritesheet` | job | Server keeps the character; export as spritesheet, ZIP or Aseprite |
| Props (trees, flowers) | `POST /create-1-direction-object`, `POST /map-objects` | job | Objects take `target_palette` and `style_images` |
| Ground tiles | `POST /create-tileset` (top-down Wang tileset) | job | `GET /tilesets/{id}` when done |
| Effects (stings, burn, poison) | `POST /vfx` | — | Not yet explored |
| UI panels | `POST /create-ui-asset`, `/generate-ui-v2` | — | Pro tier |
| Sound effects, music | `POST /sound-effects`, `POST /music` | — | Also available |

Style enums for pixflux and bitforge (they guide the result weakly):
- `outline`: single color black outline, single color outline, selective outline, lineless
- `shading`: flat, basic, medium, detailed, highly detailed shading
- `detail`: low detail, medium detail, highly detailed
- `view`: side, low top-down, high top-down
- `direction`: north, north-east, … north-west

## Suggested pipeline

1. Pick one hero sprite (the hive) and iterate on pixflux until the style is right. Save its seed and settings in `art/assets.json`.
2. Generate everything else with bitforge, using that sprite as `style_image` and one palette `color_image`, so the set matches.
3. Animate enemies with `animate-with-text-v3` from their still frame.
4. Commit the PNGs. Godot imports them with nearest filtering, already the project default.

`tools/pixellab/pixellab.py` runs a manifest of these calls. Without `--go` it only lists what it would make, so it spends nothing.
