// Finicky configuration
// See: https://github.com/johnste/finicky/wiki/Configuration

/// <reference path="./finicky.d.ts" />
import type { FinickyConfig } from 'finicky';

// System-specific Chrome profiles
const hostname = finicky.getSystemInfo().localizedName;
let personalChromeProfile = 'Profile 3';
let workChromeProfile = 'Profile 1';

if (hostname === 'josh-nichols-K9DJ2M7WK6') {
  // New work machine (rehome 2026-03-24): Work profile is default, Josh is personal
  workChromeProfile = 'Work';
  personalChromeProfile = 'Josh';
}

// Chrome PWA app IDs, from CrAppModeShortcutID in the shim's Info.plist:
//   plutil -p "$HOME/Applications/Chrome Apps.localized/Google Meet.app/Contents/Info.plist"
const chromeApps = {
  meet: 'kjgfgldnnfoeklkmfkjfagphfepbbdan',
  calendar: 'kjbdgfilnfhdoflbpgamdcdgpehopbep',
};

// Trims startup work in the throwaway "-n" forwarding process Chrome spawns
// per profile-routed open; see .claude/rules/finicky.md.
const fastLaunchArgs = ['--no-first-run', '--no-default-browser-check'];

// Finicky drops the positional URL once `args` is set, so append it explicitly or Chrome opens blank.
const inProfile = (profile: string) => (url: URL) => ({
  name: 'Google Chrome',
  profile,
  args: [...fastLaunchArgs, url.href],
});

// Open a URL in an installed Chrome PWA, as the app (its own dock icon and
// cmd-tab entry) rather than as a Chrome window. See the "Chrome PWAs" section
// of .claude/rules/finicky.md for why this specific pair of switches.
const inChromeApp = (appId: string) => (url: URL) => ({
  name: 'Google Chrome',
  profile: workChromeProfile,
  args: [
    ...fastLaunchArgs,
    `--app-id=${appId}`,
    `--app-launch-url-for-shortcuts-menu-item=${url.href}`,
  ],
});

// Slack workspace subdomain to team ID mapping
// Find your team ID: Open Slack in browser, check boot_data.team_id in page source
// Always use the T-prefixed team_id (not E-prefixed enterprise_id)
const slackTeams: Record<string, string> = {
  // For Enterprise Grid, use the team_id (T...) not enterprise_id (E...)
  gustohq: 'T0250HMT7',
  // Enterprise Grid "Copy link" uses the org host (gusto.enterprise.slack.com);
  // same workspace team_id resolves the channel within the grid.
  gusto: 'T0250HMT7',
};

// Only message, channel, and file links go to the Slack app. Everything else on
// slack.com (sign-in, SSO, /ssb/ redirects, magic links) has to reach the
// browser: the desktop app's sign-in opens a browser URL and waits for it, so
// bouncing that URL back to the app makes sign-in loop forever.
const isSlackContentLink = (url: URL) =>
  url.host.endsWith('.slack.com') &&
  /^\/(archives|files)\//.test(url.pathname);

// Example: Customize per hostname
// const hostname = finicky.getSystemInfo().name;
// if (hostname === 'your-macbook-name') {
//   personalChromeProfile = 'Profile 3';
//   workChromeProfile = 'Profile 1';
// }
//

const config: FinickyConfig = {
  // Chrome is the default for everything not explicitly routed
  defaultBrowser: 'com.google.Chrome',

  // Rewrite URLs before opening them
  rewrite: [
    {
      // Remove common tracking parameters
      match: (url: URL) => url.search.includes('utm_'),
      url: (url: URL) => {
        const params = [
          'utm_source',
          'utm_medium',
          'utm_campaign',
          'utm_term',
          'utm_content',
          'fbclid',
          'gclid',
          'ref',
        ];
        params.forEach((param) => url.searchParams.delete(param));
        return url;
      },
    },
    {
      // Rewrite Slack URLs to deep links
      // @https://github.com/johnste/finicky/wiki/Configuration-ideas#open-slack-link-in-slack-app
      match: isSlackContentLink,
      url: (url: URL) => {
        const subdomain = url.host.split('.')[0];
        const teamId = slackTeams[subdomain];

        if (!teamId) {
          // No team ID configured - return unchanged, will open in browser
          return url;
        }

        // Handle different Slack URL patterns
        const pathParts = url.pathname.split('/').filter(Boolean);

        // /archives/CXXXXXXXX or /archives/CXXXXXXXX/pXXXXXXXXXX (message permalink)
        if (pathParts[0] === 'archives' && pathParts[1]) {
          const channelId = pathParts[1];
          const messageTs = pathParts[2]; // e.g., p1234567890123456

          if (messageTs && messageTs.startsWith('p')) {
            // Message permalink - convert pXXXX to timestamp format
            const ts = messageTs.slice(1, 11) + '.' + messageTs.slice(11);
            return `slack://channel?team=${teamId}&id=${channelId}&message=${ts}`;
          }

          return `slack://channel?team=${teamId}&id=${channelId}`;
        }

        // /files/UXXXXXXXX/FXXXXXXXX (file links)
        if (pathParts[0] === 'files' && pathParts[2]) {
          return `slack://file?team=${teamId}&id=${pathParts[2]}`;
        }

        return url;
      },
    },
    {
      // Rewrite Zoom URLs to open in Zoom app with password
      // @https://github.com/johnste/finicky/wiki/Configuration-ideas#open-zoom-links-in-zoom-app-with-or-without-password
      match: (url: URL) =>
        url.host.includes('zoom.us') && url.pathname.includes('/j/'),
      url: (url: URL) => {
        try {
          const match = url.search.match(/pwd=(\w*)/);
          var pass = match ? '&pwd=' + match[1] : '';
        } catch {
          var pass = '';
        }
        const pathMatch = url.pathname.match(/\/j\/(\d+)/);
        var conf = 'confno=' + (pathMatch ? pathMatch[1] : '');
        url.search = conf + pass;
        url.pathname = '/join';
        url.protocol = 'zoommtg';
        return url;
      },
    },
  ],

  // Route specific URLs to specific browsers
  handlers: [
    // Open Slack links in Slack app
    // @https://github.com/johnste/finicky/wiki/Configuration-ideas#open-slack-link-in-slack-app
    {
      match: (url) => url.protocol === 'slack:' || url.protocol === 'slack',
      browser: 'Slack',
    },
    {
      match: isSlackContentLink,
      browser: 'Slack',
    },

    // Open Spotify links in Spotify app
    {
      match: ['open.spotify.com/*', '*.open.spotify.com/*'],
      browser: 'Spotify',
    },

    // Open Zoom links in Zoom app
    {
      match: /zoom\.us\/join/,
      browser: 'us.zoom.xos',
    },

    // Google Meet / Calendar - open in the installed PWA at the actual URL.
    {
      match: ['meet.google.com/*', '*.meet.google.com/*'],
      browser: inChromeApp(chromeApps.meet),
    },
    {
      match: 'calendar.google.com/*',
      browser: inChromeApp(chromeApps.calendar),
    },

    // Other Google Workspace apps that might work better in Chrome
    {
      match: [
        'docs.google.com/*',
        'sheets.google.com/*',
        'slides.google.com/*',
        'drive.google.com/*',
      ],
      browser: inProfile(workChromeProfile),
    },

    // Datadog - open in Chrome
    {
      match: ['*.datadoghq.com/*', 'datadoghq.com/*'],
      browser: inProfile(workChromeProfile),
    },

    // AWS - open in Chrome work profile
    {
      match: ['*.awsapps.com/*', 'awsapps.com/*'],
      browser: inProfile(workChromeProfile),
    },

    // YouTube - open in Chrome
    {
      match: ['youtube.com/*', '*.youtube.com/*', 'youtu.be/*'],
      browser: inProfile(personalChromeProfile),
    },

    // Sites that commonly have Chrome-specific optimizations
    {
      match: ['*.figma.com/*', 'figma.com/*', '*.notion.so/*', 'notion.so/*'],
      browser: 'Google Chrome',
    },

    // Work GitHub orgs - route to work Chrome profile
    {
      match: (url: URL) =>
        url.host.toLowerCase() === 'github.com' &&
        /^\/(gusto|rubyatscale)\b/i.test(url.pathname),
      browser: inProfile(workChromeProfile),
    },

    // Development/localhost - might want these in Chrome for DevTools
    {
      match: [
        'localhost*',
        '*.localhost*',
        '127.0.0.1*',
        '*.local*',
        '*.test*',
        '*.dev*',
      ],
      browser: inProfile(workChromeProfile),
    },
  ],

  // Optional: log what Finicky is doing for debugging
  options: {
    // logRequests: true,
  },
};

export default config;
