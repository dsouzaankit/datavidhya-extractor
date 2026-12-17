# DataVidhya extractor

Saves DataVidhya **Architecture Design**, **Data Modeling** and **Coding Problems** (question + solution, with diagrams where there are any), **Learn** career tracks, skill tracks, courses and projects, the hands-on **Projects** of <https://datavidhya.com/projects/>, the **Interview Sheet** of <https://datavidhya.com/interview-questions/>, and the articles of the **Blog** at <https://datavidhya.com/blog/>, as Markdown, using your own signed-in account in a separate Chromium window (the Blog needs neither).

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

1. **Sections**: any of Architecture Design, Data Modeling, Coding Problems, **Learn: Career Tracks**, **Learn: Skill Tracks**, **Projects**, **Interview Sheet**, **Blog**, or **By address** to paste problem addresses, a Learn track, course or project, or a blog article
2. **Difficulties**, not for Learn, Projects, the Interview Sheet or the Blog: Easy, Medium, Hard
3. **Which tracks**, **projects**, **sub-sections** or **articles**, only for Learn, Projects, the Interview Sheet and the Blog: those the site lists at that moment
4. **Languages**, only for Coding Problems, also those in the Interview Sheet: PySpark, Python, PostgreSQL, dbt, Scala (none ticked the first time; Enter with nothing ticked takes the highlighted one). Problems that offer none of the ticked languages are left out; a problem pasted by address or in the Interview Sheet that has none of them is saved with all of its own.
5. **Output root**: default the folder that holds `extraction_script`

**By address** takes one or more links, separated by commas or spaces. It is the only menu choice for a single problem, course or project:

| Link to | Saved in |
|---|---|
| A problem (Architecture Design, Data Modeling, Coding Problems) | `Practice\<section>\by_address\<run>\` (Coding Problems add the languages: `by_address_sql`) |
| A course, `.../learn/sql/` | `Learn\Courses\<course>\` |
| A project, `.../learn/projects/spotify-etl-airflow/` | `Learn\Projects\<project>\` |
| A track, `.../learn/tracks/sql-mastery/` | `Learn\Career Tracks\<track>\` or `Learn\Skill Tracks\<track>\` |
| A blog article, `.../blog/dbt-tutorial/` | `Blog\` |
| An Interview Sheet sub-section, `.../interview-questions/#joins` | `Interview Prep\Interview Sheet\<NN-round>\<NN-sub-section>\` |
| A page of tracks, `.../learn/tracks/` or `.../learn/tracks/skills/` | Asks which tracks, then as above |

A link to one lesson inside a course is not accepted: give the course. Pasted links are not kept for next time, so `-UseSaved` does not repeat them. `-Url` takes the same links without the menu.

Checklists: arrow keys move, Space ticks, A ticks all or none, Enter confirms, Esc cancels. If you move to an item and press Enter without ticking anything, it asks whether you meant only that item, to add it, or to keep the ticked ones. At the end a summary shows what will be saved: Enter starts, B goes back to change.

It then saves the question **and** the solution of every problem chosen. To see the problems without saving, add `-ListOnly`.

### Signing in

The first time, sign in by hand in the Chromium window when the script asks. It continues by itself; if it does not within a few seconds, refresh that page. If Google sign-in is refused there, use "Continue with email". The script waits up to 20 minutes.

The script never reads or stores your password. The sign-in is kept in the browser profile `%USERPROFILE%\.datavidhya-browser`.

### Options

`-Difficulty`, `-Url`, `-Project`, `-Sheet`, `-Blog` and `-UseSaved` skip the questions.

| Option | What it does |
|---|---|
| `-UseSaved` | Same choices as last time, without asking |
| `-Difficulty Hard` | Every problem in that list. `Easy`, `Medium`, `Hard`, `All`, or several: `Medium,Hard` |
| `-Section "Coding Problems"` | The section `-Difficulty` reads, or several separated by commas. Default: `Architecture Design` |
| `-Language sql,python` | Coding Problems: languages to save: `pyspark`, `python`, `sql`, `dbt`, `scala`. Default: all |
| `-Url <address>` | One problem, or several separated by commas; any section, no `-Section` needed. Also a Learn track, course or project: see below |
| `-Project 1,4` | Hands-on projects: numbers from the list, words from the name (`kafka,ridestream`), or `All`. See below |
| `-Sheet joins,top-n` | Interview Sheet sub-sections: ids or numbers from the list, a whole round (`sql`, `python`, `modeling`, `system-design`, `behavioral`), words from the name, or `All`. See below |
| `-Blog kafka,12` | Blog articles: words from the title or address, numbers from the list, or `All`. See below |
| `-QuestionOnly` | Question without the solution; no sign-in needed |
| `-ListOnly` | Show the problems found, save nothing |
| `-Refresh` | Fetch again problems already saved with their solution |
| `-KeepBrowser` | Leave the browser open at the end |
| `-OutDir <folder>` | Save somewhere else. Problems: `<folder>\<choices>\<run>\` (with several sections, `<folder>\<section>\<choices>\<run>\`). Learn and Projects: `<folder>\<track, course or project>\`. Interview Sheet and Blog: straight into `<folder>`, so give each its own, as both write an `index.md` there |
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
- `Cloud Labs\`, next to `Practice\`, is not made by these scripts: they neither write to it nor clean it up.

- **Question**, Architecture Design and Data Modeling: scenario or problem, business context, task or requirements, constraints, approach guide, hints, companies, topics
- **Solution**, Architecture Design: the full written walkthrough and the reference architecture diagram (`architecture.png`, `architecture.drawio`)
- **Solution**, Data Modeling: the full written walkthrough with every table (columns, types, PK/FK), the reference schema diagram (`schema.png`) and its relationships
- **Coding Problems**: problem, table schemas, examples, constraints, hints, companies, topics; then for each language the starter code and the solution with its explanation, complexity and optimization notes

## Projects

The hands-on projects of <https://datavidhya.com/projects/>. Tick **Projects** in the menu, or list them and then save the ones you want:

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1" -Project All -ListOnly
```

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1" -Project 1,4
```

- `-Project` takes numbers from that list, words from a name or address (every project that matches is saved), or `All`. The numbers follow the site's order, so list again if the site has added projects. Listing needs no browser and no sign-in.
- `-Url` also takes a project's address, `https://datavidhya.com/projects/<project>/`.

```
datavidhya_media\Practice\Projects\<project>\
  index.md                  overview, architecture diagram, what you'll learn, then every lesson with tick boxes
  architecture.png          (or .jpg, .jpeg)
  <NN-lesson>.md            with pictures in <NN-lesson>_files\
```

- Lessons are saved as in the table under Learn below: articles in full, videos as links only.
- The lessons come from a Learn project, and several projects can share one (five Spotify projects have the same six lessons). Shared lessons are fetched once and written into each project's folder.
- There are no run folders: a second run fetches only what is missing, and `-Refresh` fetches everything again.
- The site's list and a project's own page sometimes give different difficulties. The list shows the first, `index.md` the second.
- The cleanup scripts leave `Practice\Projects\` alone.

## Interview Sheet

The sheet at <https://datavidhya.com/interview-questions/>: 5 rounds (SQL, Python and PySpark, Data Modeling, System Design, Behavioral) split into sub-sections. Tick **Interview Sheet** in the menu and then the sub-sections, or list them and save the ones you want:

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1" -Sheet All -ListOnly
```

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1" -Sheet joins,top-n -Language sql
```

- `-Sheet joins -ListOnly` also shows the questions of that sub-section. Listing needs no browser and no sign-in.
- `-Url` also takes a sub-section's address, `https://datavidhya.com/interview-questions/#joins`.
- Items are Coding Problems, Data Modeling and Architecture Design questions, and short lessons. Each is saved with the same content as in its own section (lessons as in the table under Learn below).

```
datavidhya_media\Interview Prep\Interview Sheet\
  index.md                                  every sub-section, and how much of it is saved
  <NN-round>\<NN-sub-section>\
    index.md                                its items in the site's order, with tick boxes
    <NN-item>.md                            with pictures and diagrams in <NN-item>_files\
```

- Raw records are shared with the other sections, so a question saved there before is written without fetching it again, and the other way round.
- There are no run folders: a second run fetches only what is missing, and `-Refresh` fetches everything again. Choosing other languages rewrites the coding questions of the sub-sections you pick; keep your own notes in other files. Ticks in `index.md` are kept.
- If the site adds or moves items, numbers in file and folder names can change; the old files stay until you delete them.
- The cleanup scripts leave `Interview Prep\` alone; `cleanup_all.ps1` can remove the raw records of its questions, which are shared with the other sections, but not those of its lessons.

## Blog

The articles of <https://datavidhya.com/blog/>. They are public, so this needs no browser and no sign-in. To save all of them, or to fetch the ones added since:

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1" -Blog All
```

Or tick **Blog** in the menu and then the articles. `-Blog All -ListOnly` lists them with their numbers.

- `-Blog` takes numbers from that list, words from a title or address (every article that matches is saved), or `All`. `-Url` also takes an article's address.
- New articles come up unticked in the menu and `-UseSaved` leaves them out; `-Blog All` always takes every article.

```
datavidhya_media\Blog\
  index.md                  every article by category, with tick boxes
  <article>.md              with pictures in <article>_files\
extraction_script\data\blog\     raw records and pictures
```

- Saved: the full text, code, tables, pictures, the FAQ and links to related lessons. YouTube videos are links only.
- All 60 articles (December 2026) take about 15 minutes and 115 MB.
- There are no run folders: a second run fetches only what is missing. `-Refresh` fetches and rewrites every article you choose, also those the site has updated, so keep your own notes in other files. Ticks in `index.md` are kept.
- An article with a picture that did not download is saved, counted as not complete, and fetched again next time.
- The cleanup scripts leave `Blog\` and `data\blog\` alone.

## Career tracks, skill tracks, courses and projects (Learn)

Tick **Learn: Career Tracks** or **Learn: Skill Tracks** in the menu and then the tracks, or give an address:

```powershell
pwsh -File "K:\STUDY\datavidhya_media\extraction_script\run.ps1" -Url https://datavidhya.com/learn/tracks/data-engineer/
```

To choose from a list without the rest of the menu, give the page that lists the tracks: `-Url https://datavidhya.com/learn/tracks/` (career) or `-Url https://datavidhya.com/learn/tracks/skills/` (skill).

`-Url` (or **By address** in the menu) also takes one course (`.../learn/sql/`) or one project (`.../learn/projects/spotify-etl-airflow/`). `-ListOnly`, `-Refresh`, `-OutDir`, `-DelaySeconds` and `-KeepBrowser` work as for problems.

```
datavidhya_media\Learn\
  Career Tracks\<track>\
    index.md                          every lesson, with tick boxes and what is not saved
    <NN-course>\<NN-module>\<NN-lesson>.md, with pictures in <NN-lesson>_files\
    <NN-project>\<NN-lesson>.md
  Skill Tracks\<track>\              the same
  Courses\<course>\    Projects\<project>\      when only that address was given
extraction_script\data\learn\       raw records, shared by every track that holds the course
```

| Lesson | Saved |
|---|---|
| Article | Full text, code, tables and pictures |
| Video | Link to the lesson, its notes and resources. **Not the video** |
| Quiz | Questions and options. Not the answers: the site checks them on its server, and the script never submits a quiz |
| Exercise | Task, starter code, examples, hints. The solution only if you have run that exercise once on the site, which is when the site shows it; then run the script with `-Refresh` |
| Lab | What it builds and the lab's description. Not the steps inside a started lab |
| Practice problem | Question and solutions, as in Coding Problems |

- There are no run folders here: files keep their place, and a second run fetches only what is missing. `-Refresh` fetches and rewrites every lesson, so keep your own notes in other files. Ticks in `index.md` are kept.
- If the site adds or moves lessons, numbers in file names can change; the files under the old numbers stay until you delete them.
- Tracks share many courses. A lesson saved for one track is not fetched again for another: its Markdown is written from the raw record, so every track folder is complete by itself.
- Courses the site marks "Coming soon" are named at the start of the run and left out. Run the track again later to add them.
- The whole Data Engineer track is about 900 lessons, so allow roughly two hours.
- The script does not mark lessons complete.
- `cleanup.ps1` leaves `Learn\` alone. `cleanup_all.ps1` leaves both its Markdown and its raw records (`data\learn\`) alone; to fetch lessons again, use `-Refresh`.

### Links to the course resources repo

Many lessons link, under "Resources", to the site's public code repo, [DataVidhya-Data-Engineering-Course-Resources](https://github.com/darshilparmar/DataVidhya-Data-Engineering-Course-Resources). Only the links are saved, not the notebooks and code behind them.

As saved in December 2026, 382 pages link to it: 281 in `Learn\Career Tracks\data-engineer\`, 26 in `Learn\Skill Tracks\dbt-on-snowflake\` and 75 in `Practice\Projects\` (17 projects). `Blog\`, `Interview Prep\`, `Cloud Labs\` and the practice problems have none.

| Repo folder | Courses of the Data Engineer track | Also linked from |
|---|---|---|
| The whole repo | 01 fundamentals | |
| 1. Python | 02-04 Python, 14-16 PySpark, 18 Databricks | |
| 1. Python, `6. End-To-End Data Pipeline Project` | 05, 11 and 23 Spotify ETL | dbt-on-snowflake; 7 Spotify projects |
| 2. SQL | 06-07 SQL | |
| 3. Data Warehouse with Snowflake | 08 data modeling, 09 data warehouse, 10 Snowflake, 12 NiFi streaming | dbt-on-snowflake; NiFi project |
| 4. Apache Spark with Databricks | 02-04 Python, 14-16 PySpark, 17 Spotify with PySpark, 18 Databricks, 19 e-commerce on Azure | Projects: Spotify with Glue and Snowflake, Azure with Databricks and Delta Lake, ShopStream |
| 5. Apache Airflow | 20-22 Airflow, 23 Spotify, 24 crypto on GCP | Projects: 5 Spotify with Airflow, crypto |
| 6. Apache Kafka | 25-27 Kafka, 28 stock market | Stock data project |
| 7. Cloud Computing projects | 29 AWS, 30 RideStream, 31 IoT and air quality, 34 loan fraud, 35 food orders | Projects: RideStream, air quality, loan fraud, food orders |

Project pages mostly link to their own code; course lessons mostly link to a whole topic folder. Courses 13, 32 and 33 have no links.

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
2. **Raw records** of problems (`data\`, except `data\learn\` and `data\blog\`): every problem has to be fetched from the site again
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
| `learn.ps1`, `learn_tools.js`, `build_learn.py` | The same three jobs for Learn pages and Projects: saving, reading the page, writing Markdown |
| `sheet.ps1`, `build_sheet.py` | Interview Sheet: listing and saving sub-sections, writing their Markdown and indexes |
| `blog.ps1`, `build_blog.py` | Blog: listing and downloading articles; reading the page, writing Markdown and the index |
| `build_markdown.py` | Turns saved records into Markdown, writes the indexes |
| `cleanup.ps1` | Removes old run folders |
| `cleanup_all.ps1` | Removes everything, or the parts you pick |
| `cleanup_common.ps1` | Helpers for the two cleanup scripts |
| `cleanup.json` | How many runs `cleanup.ps1` kept last time |
| `data\` | Raw records; in `.gitignore`, do not publish |
