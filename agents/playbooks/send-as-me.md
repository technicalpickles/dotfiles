---
extends:
when: Posting, replying, commenting or filing something another person will read under the user's name, in Slack, Jira, Notion, a Google Doc or a GitHub issue or comment.
---

# Send as me

The voice skill covers how the text sounds. This playbook covers getting approved text to the right place and checking that it landed intact. PR titles and bodies go through the Opening a PR playbook instead. Use this one for PR comments and everything else.

1. **Load `writing-voice`** before drafting, even for a one-line reply. For Slack, keep it short: a few sentences, bullets if needed, and push details into a thread reply or a link. A multi-paragraph DM is too long.
2. **Verify the destination before drafting.** Resolve it to an id and say which one you picked: a Slack channel or DM id, a Jira issue key and project, a Notion parent page, a doc URL, or `owner/repo#N`. For Slack, confirm the user is a member of the channel. A missing membership fails the send. If the destination is ambiguous or outside the user's organization, stop and ask.
3. **Draft in chat**, one block per destination, and wait for an explicit "send" or "go ahead". The chat draft is the approval gate, so skip the tool's native draft feature unless the user asks for it. Revise in chat until they approve.
4. **Scan the approved text for the em-dash character (—)** before the write call, and fix it in place with a comma, colon, parentheses or a new sentence. A send-time hook may block it, but don't count on the hook: some destinations have none.
5. **Send exactly the approved text.** When one task posts to several destinations, approve and send them one at a time. A correction aimed at one post ("drop X") doesn't carry over to the others unless the user says so.
6. **Read it back.** Fetch what you wrote and check the parts the destination tends to mangle: link labels and URLs, code spans, text masked because it looks like a secret, line breaks and list rendering. For Slack, fetch the message or permalink. If it landed wrong, fix it with an edit and say what changed.
7. **Hand back** a link to each post, plus anything you skipped or couldn't verify.
