/// Build label baked in by `tool/build_web.sh` (`DOCK_BUILD`, set by
/// `tool/ship.sh` to commit and time); `dev` for local runs. Shown on New
/// receiving so the phone shows which build it runs.
const buildLabel = String.fromEnvironment('DOCK_BUILD', defaultValue: 'dev');
