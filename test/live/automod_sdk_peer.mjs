// The SDK's side of automod_sdk_live_test.dart: one install of uplink-sdk's TypeScript library in the space whose link
// is argv[3], on the hub argv[4] under the name argv[5], from the checkout argv[2]. Reads a command a line on stdin
// ({do: send | edit | delete | approve | rules, ...}) and answers a line of JSON for each: {state} of what it shows and holds.
import { createInterface } from 'node:readline';
import { pathToFileURL } from 'node:url';

const [, , sdk, link, hub, name] = process.argv;
const { Hub, Keys, Space, SpaceChat } = await import(pathToFileURL(`${sdk}/js/src/index.ts`).href);
const keys = Keys.generate();
const h = await Hub.connect(hub, keys, 'uplink-live-test');
const chat = await SpaceChat.open(h, Space.fromLink(link), name);
const say = (j) => process.stdout.write(`${JSON.stringify(j)}\n`);
const state = () => ({
  id: keys.id,
  shown: chat.messages.filter((m) => !m.automod).map((m) => m.id),
  texts: chat.messages.map((m) => m.text),
  held: chat.held.map((x) => x.message.id),
  level: chat.automod.level,
  role: chat.roster.roleOf(keys.id).id,
});
say(state());
for await (const line of createInterface({ input: process.stdin })) {
  const c = JSON.parse(line);
  try {
    let id;
    if (c.do === 'send') id = (await chat.send(c.text, { embeds: c.embeds })).id;
    if (c.do === 'approve') chat.approve(c.id);
    if (c.do === 'edit') chat.edit(c.id, c.text);
    if (c.do === 'delete') chat.delete(c.id);
    if (c.do === 'rules') chat.setAutomod({ ...chat.automod, level: c.level });
    if (c.do === 'close') {
      h.close();
      process.exit(0);
    }
    say({ ...state(), sent: id });
  } catch (e) {
    say({ ...state(), error: String(e) });
  }
}
