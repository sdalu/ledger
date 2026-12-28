// browser_session.cjs -- stands in for playwright-core under the browser checks
// (PLAYWRIGHT_CORE points here): the real library, but every page a
// browser opens carries the signed-in session cookie, which the shared
// test has no way to carry. Set by test/browser_run.rb:
// PLAYWRIGHT_REAL the real library, SESSION_COOKIE a JSON [name, value] or null,
// SESSION_URL the viewer's base URL. It also reports, for every page
// the checks open, each Content-Security-Policy violation of the page
// itself (not of a mockup's frame): a FAIL line, and a failing exit
// status whatever the check says.
const real = require(process.env.PLAYWRIGHT_REAL);
// null: a lan caller, which carries none.
const cookie = JSON.parse(process.env.SESSION_COOKIE);

const violations = [];

// The top document says each violation of its policy on the console, where
// the context hears it (the violation event is the same in both browsers).
const watched = async (context) => {
  await context.addInitScript(() => {
    document.addEventListener('securitypolicyviolation', (e) => {
      if (window === window.top) console.error('CSP_VIOLATION ' + e.violatedDirective + ' ' + e.blockedURI);
    });
  });
  context.on('console', (message) => {
    if (message.text().startsWith('CSP_VIOLATION ')) violations.push(message.text());
  });
};

process.on('exit', (code) => {
  for (const v of violations) console.log('FAIL csp: ' + v);
  if (violations.length && code === 0) process.exitCode = 1;
});

// A context of its own holding the cookie, as the shared test's
// newContext(options) and newPage(options) ask: a context opened for a
// script-off visit signs in as well.
const signedIn = (browser) => {
  const open = browser.newContext.bind(browser);
  browser.newContext = async (options) => {
    const context = await open(options);
    await watched(context);
    if (cookie) {
      await context.addCookies([{ name: cookie[0], value: cookie[1], url: process.env.SESSION_URL,
                                  httpOnly: true, secure: true, sameSite: 'Lax' }]);
    }
    return context;
  };
  browser.newPage = async (options) => (await browser.newContext(options)).newPage();
  return browser;
};

const launcher = (type) => ({
  launch: async (options) => signedIn(await type.launch(options)),
});

module.exports = { chromium: launcher(real.chromium), firefox: launcher(real.firefox) };
