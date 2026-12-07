#!/usr/bin/env python3
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[1]
markup=(root/'Prototype/index.html').read_text()
markup=markup.replace('<link rel="stylesheet" href="../Wapp/resources/css/aisrvadmin.css">','<style>'+ (root/'Wapp/resources/css/aisrvadmin.css').read_text()+'</style>')
for src, path in [('../Wapp/resources/js/aisrvadmin-ui.js','Wapp/resources/js/aisrvadmin-ui.js'),('prototype.js','Prototype/prototype.js')]:
    markup=markup.replace(f'<script src="{src}"></script>','<script>'+ (root/path).read_text()+'</script>')
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/chromium',args=['--no-sandbox'])
    for width,height in [(1440,900),(390,844),(320,640)]:
        page=b.new_page(viewport={'width':width,'height':height});errors=[]
        page.on('pageerror',lambda e:errors.append(str(e)))
        page.set_content(markup);page.locator('#v0').wait_for(state='visible')
        assert page.locator('#v0 h1').inner_text()=='Providers'
        page.locator('#v0 .ais-disclosure summary').click()
        page.locator('#v0 .ais-disclosure textarea').fill('Updated example')
        page.locator('#v0 .ais-disclosure button').click()
        assert 'no record changed' in page.locator('#v0 .ais-disclosure [data-feedback]').inner_text()
        page.locator('#v0 .ais-add summary').click()
        page.locator('#v0 .ais-add input').fill('new-provider')
        page.locator('#v0 .ais-add button').click()
        assert 'no record changed' in page.locator('#v0 .ais-add [data-feedback]').inner_text()
        for i in range(12):
            page.locator(f'[data-view=v{i}]').click();assert page.locator(f'#v{i}').is_visible()
            assert page.evaluate('document.documentElement.scrollWidth <= innerWidth+1'),f'overflow {width} v{i}'
        previous=page.locator('#ais-app').get_attribute('data-theme');page.locator('[data-ais-theme]').click();assert page.locator('#ais-app').get_attribute('data-theme')!=previous
        assert not errors,errors
        page.close();print(f'PASS: Chromium injected prototype {width}x{height}, 12 views, both demo forms, theme and page overflow')
    b.close()

