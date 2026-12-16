const { chromium } = require('/tmp/pr14-browser/node_modules/playwright-core');

async function main() {
  const [mode, name] = process.argv.slice(2);
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_BIN || '/usr/bin/google-chrome',
    args: ['--no-sandbox'],
  });
  try {
    const page = await browser.newPage({viewport: {width: 1440, height: 1100}, colorScheme: 'light'});
    if (mode === 'targets') {
      await page.goto('http://127.0.0.1:9090/targets');
      await page.getByText('cadvisor', {exact: false}).first().waitFor();
    } else {
      await page.goto('http://127.0.0.1:3000/login');
      await page.locator('input[name="user"]').fill('admin');
      await page.locator('input[name="password"]').fill(process.env.GRAFANA_LAB_PASSWORD);
      await page.getByRole('button', {name: 'Log in'}).click();
      await page.waitForURL(url => !url.pathname.includes('/login'));
      const path = mode === 'datasource'
        ? '/connections/datasources/edit/prometheus-lab'
        : '/d/devops-vm-laricheva?orgId=1&from=now-15m&to=now&theme=light&kiosk';
      await page.goto('http://127.0.0.1:3000' + path);
      await page.getByText(mode === 'datasource' ? 'Prometheus' : 'Container CPU', {exact: true}).first().waitFor();
    }
    await page.waitForTimeout(1700);
    await page.screenshot({path: 'evidence/screenshots/' + name + '.png', fullPage: true});
  } finally {
    await browser.close();
  }
}
main().catch(error => {console.error(error.message);process.exit(1);});
