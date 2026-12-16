# DataVidhya extractor

Saves DataVidhya **Architecture Design**, **Data Modeling** and **Coding Problems** (question + solution, with diagrams where there are any) as Markdown, using your own signed-in account in a separate Chromium window.

For personal offline study only. Do not share the saved files.

## Requirements

- **PowerShell 7** (`pwsh`): `winget install Microsoft.PowerShell`
- **Chromium**: `winget install Hibbiki.Chromium`
- **Python 3** on PATH (standard library only)
- A datavidhya.com account with access to the solutions

## Run

Right-click **`run.ps1`** > **Run with PowerShell**, or:

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1"
```

It asks for the following. Your choices are kept in `config.json` and come back ticked next time.

1. **Sections**: any of Architecture Design, Data Modeling, Coding Problems, or **By address** to paste one or more problem addresses
2. **Difficulties**: Easy, Medium, Hard
3. **Languages**, only for Coding Problems: PySpark, Python, PostgreSQL, dbt, Scala (none ticked the first time; Enter with nothing ticked takes the highlighted one). Problems that offer none of the ticked languages are left out; a problem pasted by address that has none of them is saved with all of its own.
4. **Output root**: default the folder that holds `extraction_script`

Checklists: arrow keys move, Space ticks, A ticks all or none, Enter confirms, Esc cancels. If you move to an item and press Enter without ticking anything, it asks whether you meant only that item, to add it, or to keep the ticked ones. At the end a summary shows what will be saved: Enter starts, B goes back to change.

It then saves the question **and** the solution of every problem chosen. To see the problems without saving, add `-ListOnly`.

### Signing in

The first time, sign in by hand in the Chromium window when the script asks. It continues by itself; if it does not within a few seconds, refresh that page. If Google sign-in is refused there, use "Continue with email". The script waits up to 20 minutes.

The script never reads or stores your password. The sign-in is kept in the browser profile `%USERPROFILE%\.datavidhya-browser`.

### Options

`-Difficulty`, `-Url` and `-UseSaved` skip the questions.

| Option | What it does |
|---|---|
| `-UseSaved` | Same choices as last time, without asking |
| `-Difficulty Hard` | Every problem in that list. `Easy`, `Medium`, `Hard`, `All`, or several: `Medium,Hard` |
| `-Section "Coding Problems"` | The section `-Difficulty` reads, or several separated by commas. Default: `Architecture Design` |
| `-Language sql,python` | Coding Problems: languages to save: `pyspark`, `python`, `sql`, `dbt`, `scala`. Default: all |
| `-Url <address>` | One problem, or several separated by commas; any section, no `-Section` needed |
| `-QuestionOnly` | Question without the solution; no sign-in needed |
| `-ListOnly` | Show the problems found, save nothing |
| `-Refresh` | Fetch again problems already saved with their solution |
| `-KeepBrowser` | Leave the browser open at the end |
| `-OutDir <folder>` | Save somewhere else: `<folder>\<choices>\<run>\` |
| `-Browser <path>` | Use a specific Chromium `chrome.exe` |
| `-DelaySeconds <n>` | Pause between problems (default 4) |
| `-Port <n>` | Browser debugging port (default 9228) |

## What is saved

```
datavidhya_media\
  Practice\<section>\
    <choices>\
      <run>\                        only the problems that run added
      <run>.md                      index of that folder, with tick boxes
      <run>_complete\               every problem of the list: the one to open
        <problem>.md                question, then solution
        <problem>_files\            Architecture Design and Data Modeling only
          architecture.png, architecture.drawio (editable at draw.io)   or   schema.png
      <run>_complete.md
      all_runs.md                   index of every problem saved for these choices
  extraction_script\
    config.json                     your last choices
    data\                           raw records (Architecture Design)
    data\data-modeling\            raw records (Data Modeling)
    data\coding-problems\          raw records (Coding Problems), always with every language
```

- **`<choices>`**: the difficulty, plus the languages for Coding Problems: `hard`, `hard_sql`, `medium_pyspark_python`. Each difficulty has its own folder. Problems given by address go to `by_address` (`by_address_sql`, ...).
- **`<run>`**: the time the run started, such as `2026-12-16_145433`. A run that adds nothing makes no folder.
- **`<run>_complete`**: written when a run completes the list. If the list grows later, the next run that completes it writes a new one, and the older one is renamed `<run>_complete_old`. Problems given by address get none.
- **Indexes** list problems by their first topic, with position in the site's list, companies, other topics and a link to the site. `all_runs.md` links each problem to the `_complete` copy, or else its newest run. They are written when a list finishes or is stopped.
- **Tick boxes** are kept when an index is rewritten. Each file keeps its own: a tick in `all_runs.md` does not show in a run's index. Only a new `_complete` index starts with everything ticked in any of them, so tick in `all_runs.md` or the newest `_complete.md`. Other text you add to an index is lost when it is rewritten.
- Folders from earlier runs are never written into again, so notes you add there are kept. You can delete any of them (or use `cleanup.ps1`); if you delete them all, the next run writes the problems again from the raw records.
- `.md` files lying directly in `easy\`, `medium\` or `hard\` are from before this layout (16 Dec 2026). They are left alone and not counted as saved.

- **Question**, Architecture Design and Data Modeling: scenario or problem, business context, task or requirements, constraints, approach guide, hints, companies, topics
- **Solution**, Architecture Design: the full written walkthrough and the reference architecture diagram (`architecture.png`, `architecture.drawio`)
- **Solution**, Data Modeling: the full written walkthrough with every table (columns, types, PK/FK), the reference schema diagram (`schema.png`) and its relationships
- **Coding Problems**: problem, table schemas, examples, constraints, hints, companies, topics; then for each language the starter code and the solution with its explanation, complexity and optimization notes

## Stopping and resuming

Press Enter while it runs to stop early (Ctrl+C also works); only the problem in progress is lost, and the browser closes. Run it again to continue: problems already saved with their solution are skipped, the others are retried. A problem already fetched but not yet in the folder of your current choices (for example, other languages) is written from its raw record, without fetching it again.

All of Coding Problems is about 860 problems, so expect a full run to take a few hours; it can be split over several runs.

If a solution cannot be saved (for example, your plan does not include it), the question is still saved, the file says why the solution is missing, and the run moves on.

## Cleaning up

Right-click a script > **Run with PowerShell**. Both show what they would remove and ask first; add `-WhatIf` to only look. Close `run.ps1` before using them. `K:` and other cloud or network drives have no Recycle Bin: what is removed there cannot be restored.

**`cleanup.ps1`** removes old runs. It asks how many of the newest runs to keep in each `<choices>` folder (default 3, then your last answer), and always keeps `<run>_complete`. The older `<run>` and `<run>_complete_old` folders go, with their indexes.

- It leaves a run folder alone, and says why, when it holds a file the scripts did not write, or one that was changed: your notes are kept. A problem that changed on the site since, or was written by an older version of the scripts, also counts as changed. `-IncludeChanged` removes those folders too.
- If a list is not complete yet, an old run can hold the only Markdown copy of a problem. It says so; the raw record stays, and the next run of that list writes the problem again. Until then `all_runs.md` marks it "removed by cleanup".
- Other options: `-Keep <n>`, `-OutRoot <folder>`, `-Permanent`, `-Yes` (do not ask).

**`cleanup_all.ps1`** removes everything, or the parts you pick:

1. **Markdown**: every run folder, complete copies included, and the indexes. Notes typed into saved problems go with them.
2. **Raw records** (`data\`): every problem has to be fetched from the site again
3. **Settings**: `config.json` and `cleanup.json`
4. **Browser profile**: signs you out of the site

Enter at its menu means parts 1 to 3, and Enter at the confirmation deletes; N cancels. From a command line: `-Markdown`, `-Records`, `-Settings`, `-BrowserProfile`, or `-All` for 1 to 3; plus `-RecycleBin`, `-OutRoot <folder>`, `-Yes`.

Neither script touches `.md` files lying directly in `easy\`, `medium\` or `hard\`, other folders of yours, or folders saved with `-OutDir`.

## Known limits

- A few Data Modeling problems have no solution on the site (for example `payment-processing-api-platform` and `online-marketplace-two-sided`). The question is saved and the file says so; `-Refresh` checks again.
- Some small logos (Kafka, Redis, ...) are missing or show as broken icons in `architecture.png`. Boxes, labels and arrows are complete.
- Some architecture diagrams are broken on the site itself ("Not a diagram file", for example `data-quality-monitoring-system`). When the cause is a setting repeated inside a tag, the script repairs the diagram and saves it. Any other fault is reported as "the architecture diagram did not export"; if it comes back after a second run, open the problem on the site to see the error.
- Run one copy at a time: two runs share the same Chromium window and take over each other's page.
- In some `schema.png` files tables overlap: that is how the site lays them out. The walkthrough lists every table in full.
- The script depends on the site's page layout. If the site changes, expect "question came back empty" or "solution: missing"; the selectors are in `page_tools.js`. Coding Problems are read from the data the page itself loads, not from its layout.

## Files

| File | Role |
|---|---|
| `run.ps1` | Browser, sign-in wait, saving |
| `picker.ps1` | Asks what to save |
| `config.json` | Your last choices |
| `page_tools.js` | Reads the question, solution and diagram from the page |
| `build_markdown.py` | Turns saved records into Markdown, writes the indexes |
| `cleanup.ps1` | Removes old run folders |
| `cleanup_all.ps1` | Removes everything, or the parts you pick |
| `cleanup_common.ps1` | Helpers for the two cleanup scripts |
| `cleanup.json` | How many runs `cleanup.ps1` kept last time |
| `data\` | Raw records; in `.gitignore`, do not publish |
