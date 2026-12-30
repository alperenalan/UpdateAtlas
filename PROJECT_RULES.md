# Update Atlas: this project's own rules

`README.md` says what the app is. This file holds what an agent must know before changing something.

- `Assets` and `Build` replace `__Assets__` and `__Builds__` in this project. Do not create the old folders
  again: `check_public_tree.py` refuses them. Both `Build` and the private folders stay out of Git.
