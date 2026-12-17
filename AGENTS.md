# WaveOS release workflow

For each completed version, run the relevant tests and review the staged diff. Keep local Bluetooth identifiers, readings, logs, archives and compiled artifacts out of Git. Commit the changes on main and run ./release.sh core 0.3 or ./release.sh companion 0.4 with the actual new version. Verify GitHub has the commit and tag before reporting a release. Never force-push or reuse a tag.
