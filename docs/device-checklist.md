# Device checklist

CI has no on-device model and tests answers with a script. Check these on a device with Apple Intelligence before a release that changes chat. Record the build, device and system version with the results.

**Status: not run.**

## Answers

- [ ] An answer streams in, stays readable while it grows, and is not repeated when it ends.
- [ ] Stop during an answer ends it at once and keeps the text. The next message gets an answer that knows the stopped one.
- [ ] Stop before any text puts the message back in the composer.
- [ ] A message that the guardrails refuse shows an explanation, and the next message works.
- [ ] A chat longer than the context window goes on answering, with and without automatic summaries.
- [ ] With Apple Intelligence off, or its model still downloading, the app says so.

## Saved chats

- [ ] Updating from the released version keeps the current chat, with every message.
- [ ] A chat reopened after a relaunch answers a question about its earlier messages.
- [ ] Opening another chat during an answer leaves the partial answer in the first chat only.
- [ ] On iPad and Mac, closing a window lets another window open its chat.
- [ ] On iPad and Mac, ⌘1–⌘4 and ⇧⌘N act on the front window only.

## Accessibility and sharing

- [ ] With VoiceOver, each message names its speaker, and "Answer finished", "Answer stopped" and "Answer failed" are said once.
- [ ] Scrolling up during an answer stays there; scrolling to the end follows the text again.
- [ ] At the largest accessibility text size, nothing in chat, Chats or Settings is cut off.
- [ ] Sharing to Files saves a Markdown file named after the chat, and sharing to Messages sends text or that file.
