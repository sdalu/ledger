// send_all_narrow.cjs -- send_all.cjs at the width of a phone, 390 px:
// run by test/browser_run.rb as `node send_all_narrow.cjs PAGE_URL BROWSER
// ADDRESS` on a ledger of its own.
process.env.WIDTH = '390';
require('./send_all.cjs');
