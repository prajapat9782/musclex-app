// Renders each SVG to a PNG at the requested size with a transparent background.
const { chromium } = require('playwright');
const fs = require('fs');
const jobs = JSON.parse(process.argv[2]);
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const [svg, png, size] of jobs) {
    const markup = fs.readFileSync(svg, 'utf8').replace('width="1024" height="1024"', `width="${size}" height="${size}"`);
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(`<html><body style="margin:0;background:transparent">${markup}</body></html>`);
    await page.locator('svg').screenshot({ path: png, omitBackground: true });
  }
  await browser.close();
})();
