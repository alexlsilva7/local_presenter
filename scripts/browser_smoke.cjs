// Runs against the real LanServerService started by test/browser_smoke_test.dart.
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || './browser/node_modules/playwright');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const origin = process.argv[2];
const output = path.resolve('build/verification');
fs.mkdirSync(output, { recursive: true });
const command = value => process.stdout.write(JSON.stringify({ command: value }) + '\n');
const wait = async (condition, label) => {
  const deadline = Date.now() + 20000;
  while (!(await condition())) {
    if (Date.now() > deadline) throw new Error(`Timed out: ${label}`);
    await new Promise(resolve => setTimeout(resolve, 50));
  }
};

(async () => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || 'C:/Program Files/Google/Chrome/Application/chrome.exe',
    headless: true,
  });
  const external = [], errors = [], failures = [];
  const pages = [];
  async function open(viewport, options = {}) {
    const context = await browser.newContext({ viewport, ...options });
    await context.route('**/*', route => {
      if (route.request().url().startsWith(origin + '/')) return route.continue();
      external.push(route.request().url());
      return route.abort();
    });
    const page = await context.newPage();
    await page.addInitScript(mobile => {
      if (!mobile) {
        delete Navigator.prototype.wakeLock;
        return;
      }
      window.wakeLockActions = [];
      Object.defineProperty(navigator, 'wakeLock', { value: {
        async request(type) {
          window.wakeLockActions.push(type);
          return { async release() { window.wakeLockActions.push('release'); } };
        },
      } });
    }, !!options.isMobile);
    const tracked = { page, context, state: null, socketCount: 0 };
    page.on('pageerror', error => errors.push(error.message));
    page.on('requestfailed', request => failures.push({ url: request.url(), error: request.failure()?.errorText }));
    page.on('websocket', socket => {
      tracked.socketCount++;
      socket.on('framereceived', event => {
        try { tracked.state = JSON.parse(event.payload); } catch (_) {}
      });
    });
    await page.goto(origin + '/');
    await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached' });
    await page.locator('flt-semantics-placeholder').evaluate(element => element.click());
    await wait(() => tracked.state?.status === 'waiting', 'waiting for class');
    await page.getByText('Aguardando a apresentação').waitFor();
    assert.equal(await page.getByRole('img', { name: /^Slide 1 de 4:/ }).count(), 0);
    pages.push(tracked);
    return tracked;
  }
  try {
    const desktop = await open({ width: 1440, height: 960 });
    const mobile = await open({ width: 375, height: 844 }, { isMobile: true, hasTouch: true });
    assert.deepEqual(await mobile.page.evaluate(() => window.wakeLockActions), []);
    command('start');
    await Promise.all(pages.map(({ page }) =>
      page.getByRole('img', { name: /^Slide 1 de 4:/ }).waitFor()));
    assert.match(await desktop.page.title(), /Apresentaqui/);
    const getThemeColor = page => page.locator('#apresentaqui-theme')
      .getAttribute('content').then(color => color?.toLowerCase());
    assert.equal(await getThemeColor(desktop.page), '#0d1229');
    command('changeTheme');
    await wait(async () => (await Promise.all(pages.map(p => getThemeColor(p.page))))
      .every(color => color === '#181126'), 'connected viewers apply the new theme');
    assert.ok(pages.every(p => p.state?.appearance === 'violetPink' && p.state.slideIndex === 0));
    command('restoreTheme');
    await wait(() => pages.every(p => p.state?.appearance === 'indigoCyan'), 'restore default theme');
    await mobile.page.waitForFunction(() => window.wakeLockActions.length === 1);
    for (const visibilityState of ['hidden', 'visible']) {
      await mobile.page.evaluate(state => {
        Object.defineProperty(document, 'visibilityState', { configurable: true, value: state });
        document.dispatchEvent(new Event('visibilitychange'));
      }, visibilityState);
    }
    await mobile.page.waitForFunction(() => window.wakeLockActions.length === 3);
    assert.deepEqual(await mobile.page.evaluate(() => window.wakeLockActions), ['screen', 'release', 'screen']);
    await desktop.page.setViewportSize({ width: 740, height: 960 });
    await wait(async () => {
      const slide = await desktop.page.getByRole('img', { name: /^Slide 1 de 4:/ }).boundingBox();
      const control = await desktop.page.getByRole('button', { name: 'Ver em tela cheia' }).boundingBox();
      return slide && control && control.x >= slide.x + slide.width;
    }, 'desktop controls stay alongside the slide in a tall window');
    await desktop.page.setViewportSize({ width: 1440, height: 960 });
    await desktop.page.screenshot({ path: path.join(output, 'viewer-desktop.png') });
    await mobile.page.screenshot({ path: path.join(output, 'viewer-mobile.png') });
    const desktopZoom = desktop.page.getByRole('button', { name: 'Zoom do slide' });
    const mobileZoom = mobile.page.getByRole('button', { name: 'Zoom do slide' });
    const zoomOption = name => desktop.page.getByRole('menuitem', { name, exact: true });
    assert.equal(await mobileZoom.count(), 0);
    await desktopZoom.click();
    await zoomOption('Ampliar').click();
    await desktopZoom.click();
    assert.equal(await zoomOption('Reduzir').isEnabled(), true);
    await zoomOption('Ajustar à tela').click();
    command('next');
    await wait(() => pages.every(p => p.state?.slideIndex === 1), 'synchronized slide');
    await mobile.page.getByRole('img', { name: /^Slide 2 de 4:/ }).waitFor();
    const late = await openLate({ width: 1024, height: 768 });
    assert.equal(late.state.slideIndex, 1);
    command('black');
    await wait(() => pages.every(p => p.state?.isBlack), 'black mode');
    await desktop.page.getByRole('img', { name: 'Tela preta ativada pelo apresentador' }).waitFor();
    await desktopZoom.waitFor({ state: 'hidden' });
    await desktop.page.screenshot({ path: path.join(output, 'viewer-black.png') });
    command('black');
    await wait(() => pages.every(p => p.state?.isBlack === false), 'restore slides');
    const mobileSlide = mobile.page.getByRole('img', { name: /^Slide 2 de 4:/ });
    const fullscreen = mobile.page.getByRole('button', { name: 'Ver em tela cheia' });
    await mobileSlide.waitFor();
    const landscape = { width: 844, height: 390 };
    await mobile.page.setViewportSize(landscape);
    await wait(async () => {
      const bounds = await mobileSlide.boundingBox();
      return bounds && Math.abs(bounds.height - landscape.height) <= 1;
    }, 'slide fills the landscape viewport height');
    const fit = await mobileSlide.boundingBox();
    const expand = await fullscreen.boundingBox();
    assert.ok(
      expand && expand.x >= fit.x + fit.width && expand.width >= 44 && expand.height >= 44,
      'Fullscreen remains reachable to the right of the slide',
    );
    assert.equal(await mobileZoom.count(), 0);
    await mobile.page.screenshot({ path: path.join(output, 'viewer-landscape.png') });
    await mobile.page.setViewportSize({ width: 375, height: 844 });
    await mobile.page.evaluate(() => {
      window.orientationActions = [];
      screen.orientation.lock = async orientation => {
        window.orientationActions.push({ orientation, fullscreen: !!document.fullscreenElement });
      };
      screen.orientation.unlock = () => window.orientationActions.push('unlock');
    });
    await fullscreen.tap();
    await mobile.page.waitForFunction(() => window.orientationActions.length === 1);
    assert.deepEqual(await mobile.page.evaluate(() => window.orientationActions), [
      { orientation: 'landscape', fullscreen: true },
    ]);
    const exitFullscreen = mobile.page.getByRole('button', { name: 'Sair da tela cheia' });
    await exitFullscreen.waitFor();
    assert.equal(await mobileZoom.count(), 0);
    await exitFullscreen.tap();
    await mobile.page.waitForFunction(() => !document.fullscreenElement &&
      window.orientationActions.at(-1) === 'unlock');
    await wait(async () => {
      const [slide, control] = await Promise.all([mobileSlide.boundingBox(), fullscreen.boundingBox()]);
      return slide && control && control.y >= slide.y + slide.height;
    }, 'controls return below the slide in portrait');
    await fullscreen.tap();
    await mobile.page.waitForFunction(() => window.orientationActions.length === 3);
    await mobile.page.evaluate(() => document.exitFullscreen());
    await mobile.page.waitForFunction(() => window.orientationActions.length === 4 &&
      window.orientationActions.at(-1) === 'unlock');
    await mobile.page.evaluate(() => {
      screen.orientation.lock = async () => {
        throw new DOMException('Landscape lock unavailable', 'NotSupportedError');
      };
    });
    await fullscreen.tap();
    await mobile.page.getByText('Vire o celular para ver os slides na horizontal.').last().waitFor();
    assert.equal(await mobile.page.evaluate(() => !!document.fullscreenElement), true);
    await mobile.page.evaluate(() => document.exitFullscreen());
    await fullscreen.waitFor();
    command('restart');
    await wait(() => pages.every(p => p.socketCount >= 2 && p.state?.slideIndex === 3), 'automatic reconnect');
    await desktop.page.getByRole('img', { name: /^Slide 4 de 4:/ }).waitFor();
    const sessions = pages.map(({ socketCount, state }) => ({
      socketCount, instance: state.instance, lesson: state.lesson, version: state.presentation.version,
    }));
    const newSlideResponses = pages.map(({ page }) => page.waitForResponse(response =>
      response.ok() && response.url().includes('/slides/') &&
      !response.url().includes(`/slides/${sessions[0].version}/`)));
    command('replace');
    await Promise.all(newSlideResponses);
    await Promise.all(pages.map(async (tracked, index) => {
      const { page } = tracked;
      await page.getByRole('img', { name: /^Slide 1 de 1:/ }).waitFor();
      const { socketCount, state } = tracked;
      assert.equal(socketCount, sessions[index].socketCount);
      assert.equal(state.status, 'presenting');
      assert.equal(state.slideIndex, 0);
      assert.equal(state.stepIndex, 0);
      assert.equal(state.lesson, sessions[index].lesson);
      assert.equal(state.instance, sessions[index].instance);
      assert.notEqual(state.presentation.version, sessions[index].version);
      assert.equal(page.url(), origin + '/');
    }));
    command('end');
    await wait(() => pages.every(p => p.state?.status === 'ended'), 'ended presentation');
    await desktop.page.getByText('Até a próxima aula.').waitFor();
    await mobile.page.getByText('Até a próxima aula.').waitFor();
    assert.deepEqual(await mobile.page.evaluate(() => window.wakeLockActions), ['screen', 'release', 'screen', 'release']);
    command('wait');
    await Promise.all(pages.map(({ page }) =>
      page.getByText('Aguardando a apresentação').waitFor()));
    assert.deepEqual(external, [], 'Viewer must not request internet/CDN resources');
    assert.deepEqual(errors, [], 'No browser application errors');
    const report = {
      command: 'report', result: 'passed', browser: await browser.version(),
      viewports: ['1440x960', '375x844', '1024x768', '844x390'],
      checks: ['real compiled Flutter Web', 'direct root URL', 'no CDN requests',
        'multiple viewers', 'late join', 'slide sync', 'black mode', 'fullscreen',
        'zoom menu on desktop and hidden on mobile in both orientations', 'landscape full-height slide and side controls', 'desktop side controls in tall windows',
        'mobile landscape request after entering fullscreen',
        'screen wake lock during class, on tab return and at class end', 'viewer without Wake Lock API',
        'orientation unlock after both kinds of fullscreen exit', 'manual rotation fallback',
        'automatic reconnect', 'live file replacement on the same connections', 'waiting for class', 'start without reload',
        'presentation ended', 'next class waiting'],
      externalRequests: external, errors, failures,
    };
    fs.writeFileSync(path.join(output, 'browser-report.json'), JSON.stringify(report, null, 2));
    process.stdout.write(JSON.stringify(report) + '\n');
  } finally { await browser.close(); }

  async function openLate(viewport) {
    // Same setup as open, allowing a late join at the current authoritative slide.
    const context = await browser.newContext({ viewport });
    await context.route('**/*', route => route.request().url().startsWith(origin + '/') ? route.continue() : (external.push(route.request().url()), route.abort()));
    const page = await context.newPage();
    const tracked = { page, context, state: null, socketCount: 0 };
    page.on('pageerror', error => errors.push(error.message));
    page.on('websocket', socket => { tracked.socketCount++; socket.on('framereceived', e => { try { tracked.state = JSON.parse(e.payload); } catch (_) {} }); });
    await page.goto(origin + '/');
    await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached' });
    await page.locator('flt-semantics-placeholder').evaluate(element => element.click());
    await wait(() => tracked.state?.slideIndex === 1, 'late join');
    await page.getByRole('img', { name: /^Slide 2 de 4:/ }).waitFor();
    pages.push(tracked);
    return tracked;
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
