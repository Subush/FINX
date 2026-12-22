# FINX Import & Export JSON Schemas

FINX v3.0 uses three strict, versioned JSON schemas. All imports are validated with exact field-path errors before touching SQLite. Every imported syllabus node initializes to `not_started` (0% progress), every PYQ initializes to `not_attempted`, and missing `marks` remain `null` (never fabricated).

## 1. Syllabus Format — `finx.syllabus.v1`

Supports `"mode": "tree"` (nested `children[]`) or `"mode": "flat"` (with `parent_id`).

```json
{
  "schema": "finx.syllabus.v1",
  "mode": "tree",
  "tags": [
    { "name": "High-yield", "color_hex": "#D47676" }
  ],
  "nodes": [
    {
      "id": "optional_stable_id",
      "node_type": "subject",
      "title": "Subject Title",
      "description": null,
      "priority": "A+",
      "order_index": 0,
      "tags": ["High-yield"],
      "checklists": ["Read chapter", "Draw diagram"],
      "flags": [],
      "meta": { "source_book": null, "source_page": null },
      "children": [
        {
          "node_type": "topic",
          "title": "Topic Title",
          "children": [
            {
              "node_type": "subtopic",
              "title": "Exact objective text",
              "tags": ["High-yield"]
            }
          ]
        }
      ]
    }
  ]
}
```

### Validation Rules
- `schema`: must equal `"finx.syllabus.v1"`.
- `mode`: `"tree"` or `"flat"`.
- `nodes[].title`: required non-empty string.
- `nodes[].node_type`: any non-empty string (standard or custom).
- `nodes[].priority`: `"A+"`, `"A"`, `"B"`, `"C"`, or `null`.
- `nodes[].id`: optional; if supplied, must be unique (no duplicates).
- `tags[].color_hex`: valid `#RRGGBB` or `#AARRGGBB`.
- Flat mode detects and rejects circular `parent_id` chains.

## 2. PYQ / Questions Format — `finx.pyq.v1`

```json
{
  "schema": "finx.pyq.v1",
  "tags": [],
  "questions": [
    {
      "id": "optional_stable_id",
      "collection_type": "actual_pyq",
      "question_format": "short_note",
      "programme": "IBMS",
      "system_or_unit": "General Pathology",
      "section_heading": null,
      "question_text": "Question prompt here",
      "evidence_text": null,
      "years": ["2079"],
      "year_uncertain": false,
      "marks": null,
      "priority": "A",
      "study_direction": null,
      "tags": [],
      "linked_node_ids": [],
      "linked_node_titles": ["Topic Title"],
      "flags": []
    }
  ]
}
```

### Smart Linking
- Matches `linked_node_ids` first.
- Falls back to exact, case-insensitive `linked_node_titles`.
- `marks` remains `null` if omitted.

## 3. Standalone Tags Format — `finx.tags.v1`

```json
{
  "schema": "finx.tags.v1",
  "tags": [
    { "name": "High-yield", "color_hex": "#D47676" },
    { "name": "Diagram", "color_hex": "#64A6AB" }
  ]
}
```

## Built-in Converters
- **Legacy `MASTER_SYLLABUS.json` Converter**: Transforms flat `nodes[]` + `parent_id` into strict `finx.syllabus.v1` tree JSON.
- **Markdown / Bullet Outline Converter**: Transforms `#`, `##`, `###`, `-`, `*`, and indented bullets into strict `finx.syllabus.v1` tree JSON with optional batch auto-tags.
