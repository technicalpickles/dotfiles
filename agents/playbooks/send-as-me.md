---
extends:
when: Posting, replying, commenting or filing something another person will read under the user's name, in Slack, Jira, Notion, a Google Doc or a GitHub issue or comment.
---

# Send as me

The voice skill covers how the text sounds. This playbook covers getting approved text to the right place and checking that it landed intact. PR titles and bodies go through the Opening a PR playbook instead. Use this one for PR comments and everything else.

1. **Load `writing-voice`** before drafting, even for a one-line reply. For Slack, keep it short: a few sentences, bullets if needed, and push details into a thread reply or a link. A multi-paragraph DM is too long.
2. **Verify the destination before drafting.** Resolve it to an id and say which one you picked: a Slack channel or DM id, a Jira issue key and project, a Notion parent page, a doc URL, or `owner/repo#N`. For Slack, confirm the user is a member of the channel. A missing membership fails the send. If the destination is ambiguous or outside the user's organization, stop and ask.
3. **Decide whether it needs approval.** Send without asking only when all four hold:

   - **It reports, it doesn't speak for the user.** Status, links, a ticket transition, a reply to a bot's review comment, or text the user dictated this session.
   - **The user owns where it lands.** Their own PR, ticket, doc, bean, or a DM to themselves.
   - **Only the user's organization can see it.** Not a public repo, an external or shared-with-another-org channel, or anywhere indexed publicly.
   - **The audience is already following the work.** The user, or the watchers and reviewers of that ticket or PR. Not a person it pings, someone new, or a broadcast.

   Everything else is drafted in chat, one block per destination, and waits for an explicit "send" or "go ahead": opinions, asks, commitments, pushback, @-mentions, DMs to other people, new top-level posts in shared channels, first contact with someone, anything in another person's PR, ticket, doc or channel, and anything public. A standing grant from the user counts as approval for what it names. When unsure, draft. Skip the tool's native draft feature unless asked, and revise in chat until approved.

4. **Scan the final text for the em-dash character (—)** before the write call, and fix it in place with a comma, colon, parentheses or a new sentence. A send-time hook may block it, but don't count on the hook: some destinations have none.
5. **Send exactly the approved text.** When one task posts to several destinations that need approval, approve and send them one at a time. A correction aimed at one post ("drop X") doesn't carry over to the others unless the user says so.
6. **Read it back.** Fetch what you wrote and check the parts the destination tends to mangle: link labels and URLs, code spans, text masked because it looks like a secret, line breaks and list rendering. For Slack, fetch the message or permalink. If it landed wrong, fix it with an edit and say what changed.
7. **Hand back** a link to each post, which ones went out without approval, and anything you skipped or couldn't verify.
