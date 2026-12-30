# Release process

Before the first release, update the status and remove the placeholder instructions from the README.

Start with the approved commit at the tip of `main`. Check that all CI jobs pass. Replace `X.Y.Z` with the agreed version.

```bash
git tag release-X.Y.Z
git push origin release-X.Y.Z
```

The release workflow updates the version and changelog before it creates the version tag.
