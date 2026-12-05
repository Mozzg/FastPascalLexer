# ToolsAPI for a background code style check (Delphi 11)

Research for ticket #8 (map #5). Feeds #13 (plugin model) and #14 (conditional
compilation model).

Every answer is marked:

- **[verified: source]** — read in the Delphi 11 ToolsAPI sources
  (`C:\Program Files (x86)\Embarcadero\Studio\22.0\source\ToolsAPI\`) or the
  MSBuild targets in `...\22.0\bin\`.
- **[verified: docs]** — the RAD Studio 11 help shipped with the IDE
  (`...\22.0\Help\Doc\topics.chm`, the offline copy of DocWiki; the online
  DocWiki is behind a Cloudflare challenge and was not read).
- **[verified: dcc32]** — checked with a probe program compiled by dcc32/dcc64
  35.0 on this machine.
- **[book]** — *The Delphi IDE Open Tools API* by David Hoyle, published by
  Embarcadero (`github.com/Embarcadero/OTAPI-Docs`), tested by its author.
- **[OSS]** — a pattern in a well-known open-source expert.
- **[report]** — a second-hand report (forum).
- **[inferred]** — my conclusion, not confirmed by a source; needs an IDE
  experiment before the design relies on it (see "Open questions").

## Summary

| Question | Answer |
|---|---|
| Notifiers | `IOTAIDENotifier80` (file/group open-close, `BeforeCompile` with `Cancel`, `AfterCompile` with project), `IOTACompileNotifier` (group and project started/finished, compile mode), `IOTAProjectCompileNotifier` per project (configuration + platform of the compile), `IOTAModuleNotifier`/`IOTANotifier` per module (save, modified), `IOTAProjectNotifier` (files added/removed), `INTAEditServicesNotifier` (editor view modified). |
| Order | Group started → per project: IDE `BeforeCompile` → project `BeforeCompile` → `ProjectCompileStarted` → compile → `ProjectCompileFinished` → IDE `AfterCompile` → project `AfterCompile`; then group finished. Projects of a group run one after another. |
| Delay | Yes, by blocking: every notifier is a synchronous call and the IDE waits for it. Work done in `ProjectCompileFinished` (or `BeforeCompile` of the next project) holds the next project back. Integrated Testing Helper runs external tools of several seconds in `BeforeCompile`. |
| Cancel | `IOTAIDENotifier.BeforeCompile(..., var Cancel)` cancels the compile of that project. Whether the rest of the group still compiles is not documented. |
| Defines | `IOTAProjectOptionsConfigurations.ActiveConfiguration` → `PlatformConfiguration[Project.CurrentPlatform]` → `GetValues('DCC_Define', List, True)` (inherited values merged). Plus `FRAMEWORK_<FrameworkType>` (added by the MSBuild targets), plus the compiler's predefined symbols, which ToolsAPI does not expose: the plugin needs its own table per platform. |
| Threads | ToolsAPI says nothing about threads; treat every `IOTA*`/`INTA*` call as main thread only. Snapshot the editor buffer on the main thread (`IOTAEditReader` → `UTF8ToString`), give the worker plain strings, post results with `TThread.Queue`/`Synchronize` and call `AddCompilerMessage` on the main thread. |

## 1. Notifications

### 1.1 What exists

| Event | Interface, registration | Mark |
|---|---|---|
| Project group open / close begins and ends | `IOTAIDENotifier.FileNotification`: `ofnBeginProjectGroupOpen`, `ofnEndProjectGroupOpen`, `ofnBeginProjectGroupClose`, `ofnEndProjectGroupClose`; `IOTAServices.AddNotifier` | [verified: source] (`TOTAFileNotification`, ToolsAPI.pas ~5713) |
| File (also project) opening, opened, closing; active project changed | `FileNotification`: `ofnFileOpening`, `ofnFileOpened`, `ofnFileClosing`, `ofnActiveProjectChanged`; `Cancel` can stop the operation | [verified: source], [book] |
| Project loaded / closing (with its XML node) | `IOTAProjectFileStorageNotifier.ProjectLoaded`, `ProjectClosing` (`IOTAProjectFileStorage.AddNotifier`); only called for projects whose file has a node named `GetName` — fits storing plugin data in the `.dproj`, not as a general "project opened" event | [verified: source] (ToolsAPI.pas ~9550) |
| Files added to / removed from / renamed in a project | `IOTAProjectNotifier.ModuleAdded`, `ModuleRemoved`, `ModuleRenamed`; `IOTAModule.AddNotifier` on the project module | [verified: source] (~3754) |
| File saved | `IOTANotifier.BeforeSave` / `AfterSave` of a module notifier (`IOTAModuleNotifier`, `IOTAModule.AddNotifier`) or of an editor notifier (`IOTAEditor.AddNotifier`). There is no global "file saved" event: register a notifier per module, e.g. on `ofnFileOpened`, and drop it on `Destroyed` | [verified: source] (~1408, ~2752, ~1463); "notifier per module, unregister on `Destroyed`" [verified: docs] "Notifying a Wizard of IDE Events" |
| Editor buffer changed | `IOTANotifier.Modified` of an editor/module notifier; global: `INTAEditServicesNotifier.EditorViewModified` (`IOTAEditorServices.AddNotifier`), called per edit of a view | [verified: source] (~2069, ~7628); frequency per keystroke [inferred] |
| Group compile started / finished, with mode | `IOTACompileNotifier.ProjectGroupCompileStarted(Mode)`, `ProjectGroupCompileFinished(Result)`; `IOTACompileServices.AddNotifier` | [verified: source] (~9497) |
| Project compile started / finished, with mode | `IOTACompileNotifier.ProjectCompileStarted(Project, Mode)`, `ProjectCompileFinished(Project, Result)` | [verified: source] |
| Before / after compile of a project, with cancel | `IOTAIDENotifier.BeforeCompile(Project, var Cancel)`; `IOTAIDENotifier50.BeforeCompile(Project, IsCodeInsight, var Cancel)`; `IOTAIDENotifier80.AfterCompile(Project, Succeeded, IsCodeInsight)` | [verified: source] (~5720–5763) |
| Before / after compile with configuration and platform | `IOTAProjectCompileNotifier.BeforeCompile/AfterCompile(var CompileInfo: TOTAProjectCompileInfo)` with `Mode`, `Configuration`, `Platform`, `Result`; registered per project with `IOTAProject.ProjectBuilder.AddCompileNotifier` | [verified: source] (~3508–3547); ITHelper uses it for the configuration and platform [OSS] |

Notes:

- `IOTAIDENotifier` does not tell the compile mode; take it from
  `IOTACompileNotifier.ProjectCompileStarted` (ITHelper does the same: its
  `IOTACompileNotifier` exists only "to find out what mode the compilation is
  under") [OSS: DGH2112/Integrated-Testing-Helper `ITHelper.CompileNotifier.pas`].
- `IOTAIDENotifier50/80` overloads are called only when the class implements all
  inherited interfaces; ignore calls with `IsCodeInsight = True` [book, ch. "IDE
  Compilation Events"].
- `TOTACompileMode`: `cmOTAMake`, `cmOTABuild`, `cmOTACheck`, `cmOTAMakeUnit`,
  `cmOTAClean`, `cmOTALink` [verified: source].

### 1.2 Order

For one project [report: EurekaLog support, relayed on the TMS forum, 2019;
`support.tmssoftware.com/t/existing-webapp-wont-run/11786?page=3`]:

1. `IOTACompileNotifier.ProjectGroupCompileStarted` (also for a single project)
2. `IOTAIDENotifier.BeforeCompile`
3. `IOTAProjectCompileNotifier.BeforeCompile`
4. `IOTACompileNotifier.ProjectCompileStarted`
5. compilation
6. `IOTACompileNotifier.ProjectCompileFinished`
7. `IOTAIDENotifier.AfterCompile`
8. `IOTAProjectCompileNotifier.AfterCompile`
9. `IOTACompileNotifier.ProjectGroupCompileFinished`

For a group [book, "IOTACompileNotifier" chapter, tested with dependent projects]:
`ProjectGroupCompileStarted` once, then `ProjectCompileStarted` /
`ProjectCompileFinished` "before / after each project", then
`ProjectGroupCompileFinished` once with the overall result (failure if any
project failed); `BeforeCompile` / `AfterCompile` of `IOTAIDENotifier` are
"called before each project is compiled" / "after each compilation" [book].
So steps 2–8 repeat per project and the projects are compiled one after
another; project N's `ProjectCompileFinished` comes before project N+1's
`BeforeCompile` [inferred from the book's per-project wording; the exact
interleaving in a group is an open question below].

### 1.3 Threads of the notifications

- Background compilation (Tools > Options > Environment Options) runs "a
  separate and parallel thread"; during it the user can edit files, even the
  ones being compiled; Run / Step commands always compile in the foreground
  [verified: docs "Background Compilation"].
- `TOTACompileResult.crOTABackground`: "the compile/build was started in a
  background thread. Register an IOTACompileNotifier to be informed when it is
  finished"; `IOTACompileServices.CompileProjects` returns it [verified: source].
  So with background compilation a `ProjectCompileFinished(crOTABackground)`
  may come when the thread starts, and the real result later [inferred].
- Which thread calls the notifiers during a background compile is **not
  documented**. The current plugin guards with
  `TThread.CurrentThread.ThreadID <> MainThreadID` and skips
  (`uCodeStyleCompileNotifier.pas`). Notifiers of a foreground compile come on
  the main thread [inferred: the IDE's own UI updates and ITHelper's
  `Application.ProcessMessages` in `BeforeCompile` work there].
- `IOTACompileServices.DisableBackgroundCompilation` /
  `EnableBackgroundCompilation` / `IsBackgroundCompileActive` /
  `CancelBackgroundCompile(Prompt)` exist [verified: source]. Disabling is a
  global IDE behavior change; use only around an action the plugin starts
  itself.

## 2. Delaying or cancelling a compilation

- **Cancel**: `BeforeCompile(..., var Cancel)` — "Set Cancel to True to cancel
  the compile" [verified: source]. ITHelper sets `Cancel` when a pre-compile
  tool returns an exit code > 0 [OSS, book]. Effect on the remaining projects
  of a group: not documented [open question].
- **Delay**: notifier methods are plain synchronous calls; the IDE goes on only
  when they return. ITHelper runs external processes (seconds) inside
  `BeforeCompile`, pumping messages with an idle handler, and the compile waits
  [OSS: `ProcessBeforeCompile`, `IdleHandler`]. So the plugin can hold the next
  project back by finishing its work before it returns from
  `ProjectCompileFinished` of project N (or from `BeforeCompile` of project
  N+1) [verified by the OSS pattern for `BeforeCompile`; for
  `ProjectCompileFinished` inferred].
- **Messages of project N before project N+1 compiles**: yes, if the check of N
  and its `AddCompilerMessage` calls run in N's `ProjectCompileFinished` (main
  thread, foreground compile). With a worker thread: wait in
  `ProjectCompileFinished`/next `BeforeCompile` for the worker's result list
  (event with a timeout), then add the messages on the main thread. Do not wait
  for a worker that itself uses `TThread.Synchronize`/`Queue` unless the wait
  calls `CheckSynchronize` — otherwise deadlock [inferred, standard RTL
  behavior]. Avoid `Application.ProcessMessages` in the wait: it lets the user
  start other IDE actions inside the compile [inferred].
- **Background compilation**: if the notifier comes on the compiler thread, the
  plugin may `TThread.Synchronize` its main-thread part (snapshot, messages):
  the compiler thread waits, so the next project is still held, and the main
  thread is free during a background compile [inferred; needs the experiment].
- Alternative that avoids depending on the IDE's group order: after
  `ProjectGroupCompileFinished` the plugin has all results — but then the
  messages of the first project appear only at the end. A plugin-driven build
  (`IOTACompileServices.CompileProjects([P], Mode, Wait=True, ClearMessages)`
  per project) gives full control, but replaces the IDE's own Build All
  [verified: source for the API; usefulness inferred].

## 3. Defines of the active configuration and platform

### 3.1 Project defines

- Configurations: `Project.ProjectOptions` supports
  `IOTAProjectOptionsConfigurations` [verified: source, comment "You can query
  the IOTAProjectOptions instance for this interface"]; it has
  `ActiveConfiguration`, `BaseConfiguration`, `Configurations[]`,
  `ActiveConfigurationName`, `ActivePlatformName` [verified: source ~3434–3485].
  `IOTAProject160` has `CurrentConfiguration`, `CurrentPlatform`,
  `FrameworkType` [verified: source ~3728].
- `IOTABuildConfiguration`: `Parent` (only Base returns nil),
  `PlatformConfiguration[PlatformName]`, `Platform`,
  `GetValue(PropName, IncludeInheritedValues)`,
  `GetValues(PropName, Values: TStrings, IncludeInheritedValues = True)` for
  list properties, `Merged[PropName]` (a list property containing
  `$(PropName)` merges the parent's values: child items first, then parent
  items) [verified: source ~3209–3427]. Property names are in `DCCStrs.pas`
  (`sDefine = 'DCC_Define'`) and `CommonOptionStrs.pas`
  (`sDefines = 'Defines'`) [verified: source].
- Recipe [inferred from the API; DelphiWorlds TOTAL uses
  `ActiveConfiguration.Value[...]` and `PlatformConfiguration[...]` the same
  way, OSS]:

  ```pascal
  Configs := Project.ProjectOptions as IOTAProjectOptionsConfigurations;
  Config := Configs.ActiveConfiguration;
  if Config.Platform = '' then
    Config := Config.PlatformConfiguration[Project.CurrentPlatform];  // e.g. Cfg_1_Win32
  Config.GetValues(DCCStrs.sDefine, Defines, True);                 // merged with the parents
  ```

  Caveat: in the `.dproj` the Win32 settings of Base (`Base_Win32`) are a
  separate group whose `CfgParent` is `Base`, while `Cfg_1_Win32`'s
  `CfgParent` is `Cfg_1` (see `TestApp.dproj`); MSBuild merges all four
  groups in file order. Whether `GetValues` on `Cfg_1_Win32` includes
  `Base_Win32` values is not documented [open question].
- During a compile, `IOTAProjectCompileNotifier.BeforeCompile` gives the
  configuration and platform actually being compiled (`TOTAProjectCompileInfo`),
  which may differ from the active ones in a Build Groups run [verified: source
  for the fields; semantics inferred].
- The MSBuild targets add `FRAMEWORK_<FrameworkType>` to `DCC_Define` when
  `FrameworkType` is not `None` (`CodeGear.Delphi.Targets` line 147) [verified:
  source]; FRAMEWORK_VCL / FRAMEWORK_FMX exist since 11.1 [verified: docs
  "Conditional compilation (Delphi)"]. The plugin must add it itself from
  `Project.FrameworkType`.
- Not in the project options: `{$DEFINE}` in the sources and include files,
  and units compiled from packages/search path [verified: docs — `{$DEFINE}`,
  `-D`, Project Options are the three ways].

### 3.2 Compiler version and platform defines

ToolsAPI has no call that lists the compiler's predefined symbols (searched
`ToolsAPI.pas`, `PlatformAPI.pas`) [verified: source]. The plugin needs a table
keyed by platform. dcc32/dcc64 35.0 define [verified: dcc32]:

| Win32 (dcc32) | Win64 (dcc64) |
|---|---|
| DCC, VER350, MSWINDOWS, WIN32, CPUX86, CPU386, CPU32BITS, ASSEMBLER, UNICODE, CONDITIONALEXPRESSIONS, NATIVECODE, UNDERSCOREIMPORTNAME, WEAKREF, WEAKINTFREF | DCC, VER350, MSWINDOWS, WIN64, CPUX64, CPU64BITS, ASSEMBLER, UNICODE, CONDITIONALEXPRESSIONS, NATIVECODE, WEAKREF, WEAKINTFREF |

- `CONSOLE`: defined for a console target (`DCC_ConsoleTarget`, `-CC`). With
  `{$APPTYPE CONSOLE}` in the `.dpr` and no switch, the probe showed `CONSOLE`
  **not** defined in the `.dpr` itself but defined in the units it compiles
  [verified: dcc32].
- `DEBUG` / `RELEASE` are not predefined; they come from `DCC_Define` of the
  Debug/Release configurations (`DEBUG;$(DCC_Define)`) [verified: dcc32 probe
  and `TestApp.dproj`].
- Other platforms (macOS, iOS, Android, Linux) are listed in the docs table
  [verified: docs]; not needed for a Win32/Win64 plugin but the table can
  carry them.
- `{$IF}` expressions also use constants (`CompilerVersion` = 35.0,
  `RTLVersion`), `Declared()`, `Defined()`, `SizeOf` [verified: docs]; relevant
  for #14.

## 4. Threads, editor snapshots, messages

- **Thread rules**: ToolsAPI.pas contains no statement about thread safety
  (searched "thread safe", "main thread") [verified: source]. The IDE objects
  behind the interfaces are VCL objects (the `INTA*` interfaces pass real VCL
  objects, "requires ... vclxx.bpl") [verified: source, header comment]. Treat
  every `BorlandIDEServices` / `IOTA*` / `INTA*` call as main thread only;
  hold no ToolsAPI interface in a worker [inferred, consistent with the
  "Restrictions During Background Compilation" list, docs].
- **Snapshot of an unsaved buffer** (main thread): `IOTAModuleServices.FindModule`
  → `GetModuleFileEditor(i)` as `IOTASourceEditor` → `CreateReader` →
  `GetText` in blocks. The buffer is linear text with line breaks, UTF-8
  "if the editor contains Unicode characters"; a reader must never be active
  together with an `IOTAEditWriter` [verified: source ~1576–1594]. Copy into a
  `string` (`UTF8ToString`, drop a BOM) and give the worker only the string;
  this is what `ReadEditorSource` in `uCodeStyleIDEServices.pas` already does.
  `IOTAEditor.Modified`, `IOTAEditBuffer.IsModified` and `GetCurrentDate`
  tell whether the buffer differs from the file [verified: source ~1478,
  ~7311]. For a closed file read the file in the worker (no ToolsAPI).
- To match the text the compiler sees, take the snapshot before the compile
  starts (`BeforeCompile`/`ProjectCompileStarted`): during a background compile
  the user may keep editing [verified: docs for editing; timing inferred].
- **Messages from a worker**: the worker returns plain data (file, line,
  column, code, text, severity); the main thread calls
  `IOTAMessageServices.AddCompilerMessage(FileName, MessageStr, ToolName, Kind,
  Line, Column, Parent, out LineRef)` [verified: source ~6378]. Get there with
  `TThread.Queue(nil, ...)` (non-blocking) or `TThread.Synchronize` (blocking,
  when the next compile must wait). This works because the expert is built
  with runtime packages (`rtl;vcl;designide`, `IDEPlugin/README.md`), so its
  `TThread` queue is the IDE's own and the IDE's main loop runs
  `CheckSynchronize` [inferred; a DLL with its own RTL copy would never get its
  queued calls run]. On unload call `TThread.RemoveQueuedEvents` for pending
  calls and let the worker finish first [inferred].
- The IDE clears the Build tab at the start of a compile command
  (`CompileProjects(..., ClearMessages)` parameter) [verified: source];
  messages added between the projects of one group build stay [inferred].

## Open questions (one IDE experiment answers all)

A logging expert (the open-source DGH2112/DGH-IDE-Notifiers does this, add
thread IDs) in a group of two projects, run with background compilation off
and on:

1. Exact interleaving in a group: is project 1's `ProjectCompileFinished` /
   `AfterCompile` before project 2's `BeforeCompile`?
2. Thread of each notifier with background compilation on; is there a
   `ProjectCompileFinished(crOTABackground)` and a later real one?
3. `Cancel := True` in project 2's `BeforeCompile` of a three-project group:
   does project 3 compile, and what does `ProjectGroupCompileFinished` report?
4. `GetValues('DCC_Define', ..., True)` on `Cfg_1_Win32`: does it include
   `Base_Win32` defines? Compare with the dcc command line of the build.

## Sources

- `...\22.0\source\ToolsAPI\ToolsAPI.pas` (Delphi 11, copyright 2023):
  `TOTAFileNotification` and `IOTAIDENotifier*` ~5713–5763,
  `IOTACompileNotifier`/`IOTACompileServices` ~9497–9535,
  `TOTACompileResult` ~1027, `IOTAProjectCompileNotifier` ~3508–3547,
  `IOTABuildConfiguration*` and `IOTAProjectOptionsConfigurations*`
  ~3193–3485, `IOTAProject160` ~3728, `IOTAEditReader` ~1576–1594,
  `IOTAMessageServices70/80` ~6371–6412, OTA/NTA header ~392.
- `...\22.0\source\ToolsAPI\DCCStrs.pas`, `CommonOptionStrs.pas`, `PlatformAPI.pas`.
- `...\22.0\bin\CodeGear.Delphi.Targets` lines 147–148.
- RAD Studio 11 help (`topics.chm`): "Background Compilation",
  "Conditional compilation (Delphi)", "Notifying a Wizard of IDE Events".
- David Hoyle, *The Delphi IDE Open Tools API* v1.2,
  `github.com/Embarcadero/OTAPI-Docs`.
- DGH2112/Integrated-Testing-Helper: `ITHelper.IDENotifierInterface.pas`
  (`ProcessBeforeCompile`), `ITHelper.CompileNotifier.pas`.
- DelphiWorlds/TOTAL: `DW.OTA.Helpers.pas` (active build configuration).
- TMS support forum, EurekaLog's notifier order (2019).
- dcc32/dcc64 35.0 probe (scratchpad, not in the repository).
