---
name: check-setup
description: Checks that this computer can edit and publish the Fuse website, with a harmless end-to-end test that never touches the live site. Use when someone has just installed, or says "check my setup", "vérifie mon installation", or that publishing no longer works.
---

# Check the setup

The person in front of the screen is not a developer. Announce in one
sentence that you will run a short test and that **the live site will not
change**. Then do all the steps without asking anything in between.

**One command per call**, written exactly as below, without `;`, `&&`, `|`
or `cd`: that is how the permissions of this folder recognise it, and the
person has fewer questions to answer. If ordinary commands are refused, the
folder is not trusted yet: ask the person to quit Claude, open the
`fuse-website` folder again and answer **yes** to the trust question.

0. **The tools.** `git --version` and `gh --version`. If one is not found,
   use the full paths of §10 of `CLAUDE.md` (or add those folders to the
   PATH of the session), and say at the end that quitting and reopening
   Claude settles it for good.
1. **The folder.** `git remote get-url origin` ends in
   `fuse-consulting/website`; `git status --short` is empty. If files are
   already modified, stop and say which: never delete them. Then
   `git fetch origin`.
2. **The account.** `gh auth status`, then `gh api user --jq .login`, show a
   GitHub account.
   `gh repo view fuse-consulting/website --json viewerPermission` must
   answer `WRITE`, `MAINTAIN` or `ADMIN`.
3. **The real test.** Today's date is `D` (YYYY-MM-DD), the GitHub account
   is `U`.
   - `git switch -c request/D-setup-check-U origin/main` (if that branch
     already exists on GitHub, add `-2`, `-3`…).
   - In `index.html`, right after the `<body…>` tag, add exactly this one
     line: `<p style="margin:0;padding:14px 20px;background:var(--lime);color:var(--ink);text-align:center;font-weight:700">Setup check: this green band is only in the test preview.</p>`
   - Open `index.html` in the browser (`open index.html` on a Mac,
     `start index.html` on Windows).
   - `git add index.html`, commit "Setup check (not to publish)",
     `git push -u origin <branch>`, then `gh pr create` with the title
     "Setup check, not to publish" and one sentence of text.
   - Wait for Cloudflare: `gh pr checks <number> --watch`, two or three
     minutes at most. Read the preview address in
     `gh pr view <number> --comments` ("Branch Preview URL").
4. **Clean up, always**, even if a step failed: `gh pr close <number>`,
   then `git push origin --delete <branch>`, `git switch main`,
   `git branch -D <branch>`. These two deletions concern only
   the test branch you have just created.
5. **Never** merge this proposal, never tag, never edit `CHANGELOG.md`.

## The answer

Five lines at most, each with ✅ or ❌: the folder, the GitHub account (its
name) and its right to edit, the page seen on the computer, the proposal
sent, the preview built by Cloudflare. Then:

- the preview address, saying that it asks for a code sent by email, and
  that Marc-Antoine must add the person if the code never arrives. The
  address keeps working after the clean-up;
- if everything is ✅: "You can write your first request", with two examples
  taken from the site as it is today, in the form *page, section, current
  text, new text*;
- if something is ❌: what it means in plain words, who does what, and the
  exact message to send to Marc-Antoine.
