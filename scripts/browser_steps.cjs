const { chromium } = require(process.env.PLAYWRIGHT_MODULE || './browser/node_modules/playwright');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const origin = process.argv[2];
const output = path.resolve('build/verification');
const command = value => process.stdout.write(JSON.stringify({ command: value }) + '\n');
const wait = async (condition, label) => {
  const deadline = Date.now() + 20000;
  while (!(await condition())) {
    if (Date.now() > deadline) throw new Error(`Timed out: ${label}`);
    await new Promise(resolve => setTimeout(resolve, 50));
  }
};
(async () => {
  fs.mkdirSync(output, { recursive: true });
  const browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || 'C:/Program Files/Google/Chrome/Application/chrome.exe', headless: true });
  const external = [], errors = [], pages = [], images = new Set();
  async function open(viewport, hasTouch = false) {
    const context = await browser.newContext({ viewport, hasTouch });
    await context.route('**/*', route => route.request().url().startsWith(origin + '/') ? route.continue() : (external.push(route.request().url()), route.abort()));
    const page = await context.newPage();
    // Flutter's semantic `img` nodes can report no CDP box model even though
    // they are laid out; fall back to the DOM rectangle so geometry checks work.
    const locatorPrototype = Object.getPrototypeOf(page.locator('body'));
    if (!locatorPrototype.__domBoundingBox) {
      const nativeBoundingBox = locatorPrototype.boundingBox;
      locatorPrototype.boundingBox = async function (options) {
        const native = await nativeBoundingBox.call(this, options);
        if (native) return native;
        return this.evaluate(element => {
          const { x, y, width, height } = element.getBoundingClientRect();
          return width > 0 && height > 0 ? { x, y, width, height } : null;
        }).catch(() => null);
      };
      locatorPrototype.__domBoundingBox = true;
    }
    const tracked = { page, context, state: null, sockets: 0 };
    page.on('pageerror', e => errors.push(e.message));
    page.on('console', message => { if (message.type() === 'error' || message.text().includes('Ignoring')) console.error(message.text()); });
    page.on('response', response => {
      if (response.url().includes('/slides/') && response.ok()) images.add(new URL(response.url()).pathname);
    });
    page.on('websocket', socket => {
      tracked.sockets++;
      socket.on('framereceived', e => {
        try {
          const message = JSON.parse(e.payload);
          if (message.type !== 'laser' && message.type !== 'annotations') tracked.state = message;
        } catch (_) {}
      });
    });
    await page.goto(origin + '/');
    await page.locator('flt-semantics-placeholder').waitFor({ state: 'attached' });
    await page.locator('flt-semantics-placeholder').evaluate(el => el.click());
    pages.push(tracked);
    try { await wait(() => tracked.state?.status === 'presenting', 'initial snapshot'); }
    catch (error) {
      await page.screenshot({path: path.join(output, 'viewer-steps-failure.png')});
      console.error(JSON.stringify({errors,external,state:tracked.state})); throw error;
    }
    return tracked;
  }
  async function position(slide, step) {
    await wait(() => pages.every(p => p.state?.slideIndex === slide && p.state?.stepIndex === step), `position ${slide}/${step}`);
    const label = slide === 0 ? new RegExp(`^Slide 1 de 2, etapa ${step}:`) : /^Slide 2 de 2:/;
    for (const tracked of pages) await tracked.page.getByRole('img', { name: label }).waitFor();
  }
  async function checkLaser(tracked, step, visible, zoom = 1, fittedBounds = null, color = [243, 47, 69], point = {x: .72, y: .60}) {
    const slide = tracked.page.getByRole('img', {name: new RegExp(`^Slide 1 de 2, etapa ${step}:`)});
    const bounds = fittedBounds ?? await slide.boundingBox();
    assert.ok(bounds);
    const clip = {
      x: Math.floor(bounds.x + bounds.width * (.5 + (point.x - .5) * zoom)),
      y: Math.floor(bounds.y + bounds.height * (.5 + (point.y - .5) * zoom)),
      width: 1, height: 1,
    };
    const deadline = Date.now() + 5000;
    while (Date.now() < deadline) {
      const png = await tracked.page.screenshot({clip});
      const pixel = await tracked.page.evaluate(async base64 => {
        const bytes = Uint8Array.from(atob(base64), character => character.charCodeAt(0));
        const bitmap = await createImageBitmap(new Blob([bytes], {type: 'image/png'}));
        const canvas = new OffscreenCanvas(1, 1);
        const ctx = canvas.getContext('2d');
        ctx.drawImage(bitmap, 0, 0);
        bitmap.close();
        return [...ctx.getImageData(0, 0, 1, 1).data];
      }, png.toString('base64'));
      const matches = typeof color === 'function'
        ? color(pixel)
        : color.every((component, channel) => Math.abs(pixel[channel] - component) <= 5);
      if (matches === visible) return;
      await new Promise(resolve => setTimeout(resolve, 50));
    }
    throw new Error(`Laser ${visible ? 'missing' : 'still visible'} at ${JSON.stringify(clip)} for slide ${JSON.stringify(bounds)}`);
  }
  async function pinch(tracked, bounds) {
    const session = await tracked.context.newCDPSession(tracked.page);
    const x = Math.round(bounds.x + bounds.width / 2);
    const y = Math.round(bounds.y + bounds.height / 2);
    const points = distance => [
      {x: x - distance, y, id: 1},
      {x: x + distance, y, id: 2},
    ];
    try {
      await session.send('Input.dispatchTouchEvent', {type: 'touchStart', touchPoints: points(30)});
      for (const distance of [40, 65, 85, 105]) {
        await session.send('Input.dispatchTouchEvent', {type: 'touchMove', touchPoints: points(distance)});
      }
      await session.send('Input.dispatchTouchEvent', {type: 'touchEnd', touchPoints: []});
    } finally { await session.detach(); }
  }
  async function slideBounds(tracked) {
    const slide = tracked.page.getByRole('img', { name: /^Slide / });
    let bounds = null;
    await wait(async () => {
      bounds = await slide.evaluate(element => {
        const { x, y, width, height } = element.getBoundingClientRect();
        return width > 0 && height > 0 ? { x, y, width, height } : null;
      }).catch(() => null);
      return bounds !== null;
    }, 'slide bounds');
    return bounds;
  }
  async function swipe(tracked, direction) {
    const bounds = await slideBounds(tracked);
    assert.ok(bounds);
    const x = Math.round(bounds.x + bounds.width / 2);
    const y = Math.round(bounds.y + bounds.height / 2);
    const session = await tracked.context.newCDPSession(tracked.page);
    try {
      await session.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
      for (const distance of [24, 56, 92]) {
        await session.send('Input.dispatchTouchEvent', {
          type: 'touchMove', touchPoints: [{ x: x + direction * distance, y }],
        });
      }
      await session.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    } finally { await session.detach(); }
  }
  async function tapEdge(tracked, direction, touch = false) {
    const bounds = await slideBounds(tracked);
    assert.ok(bounds);
    const x = direction < 0 ? bounds.x + 12 : bounds.x + bounds.width - 12;
    const y = bounds.y + 12;
    if (touch) await tracked.page.touchscreen.tap(x, y);
    else await tracked.page.mouse.click(x, y);
  }
  try {
    const desktop = await open({ width: 1440, height: 960 });
    const mobile = await open({ width: 375, height: 844 }, true);
    await position(0, 0);
    await swipe(mobile, -1);
    await tapEdge(mobile, 1, true);
    await mobile.page.getByRole('img', { name: /^Slide 1 de 2, etapa 0:/ }).waitFor();
    const metadata = await (await desktop.page.request.get(origin + '/viewer-build.json')).json();
    assert.match(metadata.build, /^[0-9a-f]{64}$/);
    assert.equal(metadata.protocol, 3);
    const bootstrapRequest = await desktop.page.evaluate(() => performance.getEntriesByType('resource').map(r => r.name).find(name => name.includes('/flutter_bootstrap.js?build=')));
    assert.ok(bootstrapRequest?.endsWith(metadata.build));
    command('next'); await position(0, 1);
    assert.equal(desktop.state.presentation.slides[0].firstStep, 1);
    assert.equal(desktop.state.presentation.slides[0].frames.length, 1);
    await wait(() => images.has(desktop.state.presentation.slides[0].url), 'step image fetched');
    await desktop.page.waitForTimeout(350);
    await desktop.page.screenshot({ path: path.join(output, 'viewer-step-desktop.png') });
    await mobile.page.screenshot({ path: path.join(output, 'viewer-step-mobile.png') });
    command('laser');
    await checkLaser(desktop, 1, true);
    await checkLaser(mobile, 1, true);
    const annotationPoint = {x: .50, y: .77};
    const annotationColor = [37, 99, 235];
    command('annotation');
    await checkLaser(desktop, 1, true, 1, null, annotationColor, annotationPoint);
    const late = await open({ width: 1024, height: 768 }); await position(0, 1);
    await checkLaser(late, 1, true, 1, null, annotationColor, annotationPoint);
    await checkLaser(late, 1, true);
    const mobileFit = await mobile.page.getByRole('img', {name: /^Slide 1 de 2, etapa 1:/}).boundingBox();
    assert.ok(mobileFit);
    await mobile.page.mouse.click(mobileFit.x + mobileFit.width / 2, mobileFit.y + mobileFit.height / 2);
    await mobile.page.waitForTimeout(350);
    await mobile.page.keyboard.press('=');
    await mobile.page.keyboard.press('=');
    await checkLaser(mobile, 1, true, 1.5, mobileFit);
    await checkLaser(mobile, 1, true, 1.5, mobileFit, annotationColor, annotationPoint);
    await mobile.page.screenshot({path: path.join(output, 'viewer-zoom-mobile.png')});
    await checkLaser(desktop, 1, true);
    command('laser-style');
    await checkLaser(mobile, 1, true, 1.5, mobileFit, [101, 204, 255]);
    await checkLaser(desktop, 1, true, 1, null, [101, 204, 255]);
    await mobile.page.screenshot({path: path.join(output, 'viewer-laser-custom-mobile.png')});
    const trailPoint = {x: .54, y: .66};
    const trailColor = ([r, g, b]) => r > g + 55 && r > b + 45;
    command('laser-trail');
    await Promise.all([
      checkLaser(mobile, 1, true, 1.5, mobileFit, trailColor, trailPoint),
      checkLaser(desktop, 1, true, 1, null, trailColor, trailPoint),
    ]);
    await Promise.all([
      checkLaser(mobile, 1, false, 1.5, mobileFit, trailColor, trailPoint),
      checkLaser(desktop, 1, false, 1, null, trailColor, trailPoint),
    ]);
    command('next'); await position(0, 2);
    await checkLaser(mobile, 2, true, 1.5, mobileFit, annotationColor, annotationPoint);
    await checkLaser(mobile, 2, false, 1.5, mobileFit, [101, 204, 255]);
    command('laser');
    await checkLaser(mobile, 2, true, 1.5, mobileFit);
    await mobile.page.keyboard.press('0');
    await checkLaser(mobile, 2, true, 1, mobileFit);
    await pinch(mobile, mobileFit);
    await wait(async () => {
      const bounds = await mobile.page.getByRole('img', {name: /^Slide 1 de 2, etapa 2:/}).boundingBox();
      return bounds?.height > mobileFit.height + 8;
    }, 'two-finger pinch increases local zoom');
    command('next'); await position(1, 0);
    command('previous'); await position(0, 2);
    await wait(async () => {
      const bounds = await mobile.page.getByRole('img', {name: /^Slide 1 de 2, etapa 2:/}).boundingBox();
      return bounds && Math.abs(bounds.height - mobileFit.height) < 2;
    }, 'a new slide restores fit');
    command('previous'); await position(0, 1);
    command('black'); await wait(() => pages.every(p => p.state.isBlack), 'black screen');
    command('black'); await position(0, 1);
    command('restart');
    await wait(() => pages.every(p => p.sockets >= 2 && p.state?.stepIndex === 2), 'step reconnection');
    await position(0, 2);
    const navigation = name => mobile.page.getByRole('button', { name: new RegExp('^' + name + '( \\(.*\\))?$') });
    const viewerStatus = label => mobile.page.getByRole('group', { name: label, exact: true })
      .or(mobile.page.locator('flt-semantics').getByText(label, { exact: true }))
      .first();
    const step = (tracked, number) =>
      tracked.page.getByRole('img', { name: new RegExp(`^Slide 1 de 2, etapa ${number}:`) });
    const secondSlide = tracked => tracked.page.getByRole('img', { name: /^Slide 2 de 2:/ });
    const chooseSecond = async tracked => {
      await tracked.page.getByRole('button', { name: /^Slide 1 de 2/ }).click();
      await tracked.page.getByRole('textbox', { name: 'Número ou título' }).fill('2');
      await tracked.page.getByRole('button', { name: /^2\. / }).click();
      await secondSlide(tracked).waitFor();
    };
    command('review');
    await navigation('Anterior').waitFor();
    await swipe(mobile, 1);
    await step(mobile, 1).waitFor();
    await viewerStatus('Em revisão').waitFor();
    await navigation('Voltar ao vivo').waitFor({ state: 'visible' });
    command('whiteboard');
    const board = tracked => tracked.page.getByRole('img', {name: 'Quadro branco', exact: true});
    await Promise.all([board(desktop).waitFor(), board(mobile).waitFor()]);
    assert.equal(await navigation('Anterior').count(), 0);
    command('annotation');
    const boardBounds = await board(desktop).boundingBox();
    await checkLaser(desktop, 2, true, 1, boardBounds, annotationColor, annotationPoint);
    command('preview-move');
    const movedPoint = {x: .50, y: .52};
    await checkLaser(desktop, 2, true, 1, boardBounds, annotationColor, movedPoint);
    await checkLaser(desktop, 2, false, 1, boardBounds, annotationColor, annotationPoint);
    const arrival = await open({width: 960, height: 600});
    await board(arrival).waitFor();
    const arrivalBounds = await board(arrival).boundingBox();
    await checkLaser(arrival, 2, true, 1, arrivalBounds, annotationColor, movedPoint);
    await checkLaser(arrival, 2, false, 1, arrivalBounds, annotationColor, annotationPoint);
    command('cancel-move');
    await checkLaser(arrival, 2, true, 1, arrivalBounds, annotationColor, annotationPoint);
    await arrival.context.close();
    pages.pop();
    const snapshotsBeforeBoardReconnect = pages.map(tracked => tracked.state);
    command('disconnect');
    await viewerStatus('Sem conexão').waitFor();
    command('clear-annotations');
    command('reconnect');
    await wait(() => pages.every((tracked, index) =>
      tracked.state !== snapshotsBeforeBoardReconnect[index] &&
      tracked.state?.isWhiteboard && !tracked.state.annotations?.['whiteboard:']
    ), 'whiteboard snapshot on reconnect');
    await viewerStatus('Sem conexão').waitFor({state: 'hidden'});
    await checkLaser(desktop, 2, false, 1, await board(desktop).boundingBox(), annotationColor, annotationPoint);
    await board(mobile).waitFor();
    command('annotation');
    await checkLaser(desktop, 2, true, 1, boardBounds, annotationColor, annotationPoint);
    command('black');
    await mobile.page.getByRole('img', {name: 'Tela preta ativada pelo apresentador'}).waitFor();
    command('black');
    await board(mobile).waitFor();
    await checkLaser(desktop, 2, true, 1, await board(desktop).boundingBox(), annotationColor, annotationPoint);
    command('whiteboard');
    await step(mobile, 1).waitFor();
    await step(desktop, 2).waitFor();
    await tapEdge(mobile, 1, true);
    await step(mobile, 2).waitFor();
    await tapEdge(mobile, -1, true);
    await step(mobile, 1).waitFor();
    await tapEdge(desktop, -1);
    await step(desktop, 1).waitFor();
    await tapEdge(desktop, 1);
    await step(desktop, 2).waitFor();
    await desktop.page.getByRole('button', { name: 'Voltar ao vivo' }).click();
    await step(desktop, 2).waitFor();
    await swipe(mobile, -1);
    await step(mobile, 2).waitFor();
    await swipe(mobile, 1);
    await step(mobile, 1).waitFor();
    command('laser');
    await checkLaser(desktop, 2, true);
    await checkLaser(mobile, 1, false);
    command('next');
    await secondSlide(desktop).waitFor();
    await step(mobile, 1).waitFor();
    command('previous');
    await step(desktop, 2).waitFor();
    await chooseSecond(desktop);
    command('black');
    await mobile.page.getByRole('img', { name: 'Tela preta ativada pelo apresentador' }).waitFor();
    assert.equal(await navigation('Anterior').count(), 0);
    command('black');
    await step(mobile, 1).waitFor();
    await secondSlide(desktop).waitFor();
    command('disconnect');
    await viewerStatus('Sem conexão').waitFor();
    assert.equal(await navigation('Voltar ao vivo').count(), 0);
    await step(mobile, 1).waitFor();
    command('reconnect');
    await wait(() => pages.every(p => p.sockets >= 3), 'individual positions reconnect');
    await navigation('Próximo').waitFor();
    await step(mobile, 1).waitFor();
    await secondSlide(desktop).waitFor();
    await navigation('Voltar ao vivo').click();
    await step(mobile, 2).waitFor();
    await viewerStatus('Ao vivo').waitFor();
    await viewerStatus('Em revisão').waitFor({ state: 'hidden' });
    command('live');
    await step(desktop, 2).waitFor();
    assert.equal(await navigation('Anterior').count(), 0);

    command('new-lesson');
    await position(0, 0);
    command('free');
    await chooseSecond(mobile);
    await step(desktop, 0).waitFor();
    await mobile.page.setViewportSize({ width: 844, height: 390 });
    await navigation('Anterior').click();
    await step(mobile, 2).waitFor();
    await mobile.page.screenshot({ path: path.join(output, 'viewer-reading-landscape.png') });
    await mobile.page.setViewportSize({ width: 667, height: 240 });
    await wait(
      () => navigation('Ver em tela cheia').evaluateAll(buttons => buttons.some(button => {
        const bounds = button.getBoundingClientRect();
        return bounds.height >= 44 && bounds.top >= 0 && bounds.bottom <= 240;
      })),
      'fullscreen inside the short landscape viewport',
    );
    assert.equal(await navigation('Zoom do slide').count(), 0);
    await mobile.page.setViewportSize({ width: 844, height: 390 });
    command('review');
    await step(mobile, 0).waitFor();
    assert.equal(await navigation('Próximo').isDisabled(), true);
    assert.equal(await navigation('Voltar ao vivo').count(), 0);

    assert.deepEqual(external, []);
    assert.deepEqual(errors, []);
    const report = { command: 'report', result: 'passed', checks: ['same-slide step rendering','whiteboard overrides review, syncs draft and committed marks, reconnects and restores position after blackout','annotations render for late arrivals, stay aligned while zoomed and are scoped by step','desktop and mobile','late step join','previous step','slide boundaries','black retains step','reconnect to latest step','synchronized laser position','laser cleared on step change','local zoom by keyboard and pinch','laser alignment while zoomed','temporary laser trail fades on desktop and zoomed phone','zoom preserved between steps and reset between slides','independent review and reconnect','furthest slide after presenter goes back','free navigation and mode restriction','horizontal swipe navigation','slide edge navigation by click and touch','return to live via status button','landscape navigation','no external resources'], externalRequests: external, errors };
    fs.writeFileSync(path.join(output, 'browser-steps-report.json'), JSON.stringify(report, null, 2));
    process.stdout.write(JSON.stringify(report) + '\n');
  } catch (error) {
    for (let i = 0; i < pages.length; i++) {
      await pages[i].page.screenshot({path: path.join(output, `viewer-steps-failure-${i}.png`)});
      console.error(JSON.stringify({state: pages[i].state, errors, buttons: await pages[i].page.evaluate(() => [...document.querySelectorAll('[role=button]')].map(e => (e.getAttribute('aria-label') || '') + '|' + e.textContent + '|' + (e.getAttribute('aria-description') || ''))), labels: await pages[i].page.locator('[aria-label]').evaluateAll(elements => elements.map(e => [e.getAttribute('role'), e.getAttribute('aria-label')]))}));
    }
    throw error;
  } finally { await browser.close(); }
})().catch(e => { console.error(e); process.exitCode = 1; });
