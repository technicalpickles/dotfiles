import { View, div } from 'gpui-kit';
import {
  exec,
  focused,
  nextCommand,
  panes,
  run,
  terminals,
  appHome,
  checking,
} from 'herdr';

// Palette entries may only name this mod's own commands, so each is forwarded to herdr-nvim; needs a shown copy to receive them.
const bin = () => `${appHome()}/mods/herdr-nvim/bin/herdr-nvim`;

async function togglePreview() {
  const here = focused();
  if (!here?.tab) return;
  const tab = here.tab;
  const preview = panes().some(
    (p) => p.tab === tab && p.terminal === null && p.mod === 'herdr-nvim'
  );
  if (preview) return run(`herdr-nvim.swap:${tab}:`);
  const terminal =
    terminals().find((t) => t.labels?.['herdr-nvim.sidebar'] === tab)
      ?.address ?? null;
  const ctx = JSON.stringify({ space: here.space, tab, terminal });
  const out = await exec(bin(), ['app-current', '--ctx', ctx]).catch(
    () => null
  );
  let file = null;
  try {
    file = out?.code === 0 ? JSON.parse(out.stdout).file : null;
  } catch {}
  if (file) run(`herdr-nvim.swap:${tab}:${encodeURIComponent(file)}`);
}

export default class HerdrNvimPalette extends View {
  init(_props, cx) {
    if (checking()) return;
    cx.spawn(async (cx) => {
      for (;;) {
        const c = await nextCommand();
        const name = typeof c === 'string' ? c : c?.name;
        if (name === 'pick') run('herdr-nvim.pick');
        else if (name === 'reveal') run('herdr-nvim.reveal');
        else if (name === 'sidebar') run('mod.open', { name: 'herdr-nvim' });
        else if (name === 'preview') await togglePreview();
      }
    });
  }

  render() {
    return div().size(0);
  }
}
