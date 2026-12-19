## My Configurations ##

* bash
* vim
* python
* cscope, ctags
* grc
* git, hg

## iTerm2

Link the Dev profile from the repository root.

```zsh
profiles="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
mkdir -p "$profiles"
ln -s "$PWD/iterm2/Dev.json" "$profiles/Dev.json"
```

Set Dev as the default under Settings → Profiles.
