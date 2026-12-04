import http.server,threading,functools,os,tempfile,zipfile
from playwright.sync_api import sync_playwright
from openpyxl import load_workbook
root=os.path.abspath('public')
server=http.server.ThreadingHTTPServer(('127.0.0.1',8765),functools.partial(http.server.SimpleHTTPRequestHandler,directory=root)); threading.Thread(target=server.serve_forever,daemon=True).start()
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/usr/bin/chromium',args=['--no-sandbox']); page=b.new_page(viewport={'width':1440,'height':1000},accept_downloads=True); errors=[];page.on('pageerror',lambda e:errors.append(str(e)));page.goto('http://localhost:8765/');page.wait_for_selector('.metrics');page.screenshot(path='/tmp/casa-flores-vista.png',full_page=False)
 assert 'DEMOSTRACIÓN LOCAL' in page.locator('body').inner_text()
 page.locator('[data-act=nav][data-id=rooms]').first.click();assert page.locator('button.unit').count()==15; assert page.locator('.floorhead').first.inner_text().startswith('PISO 4');page.locator('.floor:nth-of-type(2)').count()
 page.locator('[data-act=roomdetail][data-id="401"]').click();assert 'Lely' in page.locator('main').inner_text();page.locator('[data-act=attach][data-id="photo|l0|Antes"]').click();page.locator('#f-file').set_input_files({'name':'prueba.png','mimeType':'image/png','buffer':open(root+'/icon-192.png','rb').read()});page.locator('#editform button[type=submit]').click();page.wait_for_selector('.file');assert 'Subida:' in page.locator('.file').first.inner_text()
 page.locator('[data-act=nav][data-id=expenses]').first.click();page.locator('[data-act=expense]').first.click();page.locator('#f-amount').fill('25');page.locator('#f-file').set_input_files({'name':'boleta.png','mimeType':'image/png','buffer':open(root+'/icon-192.png','rb').read()});page.locator('#editform button[type=submit]').click();page.wait_for_timeout(400);assert 'boleta.png' in page.locator('main').inner_text(), page.locator('body').inner_text()[-1000:]
 page.locator('[data-act=nav][data-id=houseDocs]').first.click();assert 'boleta.png' in page.locator('main').inner_text()
 page.locator('[data-act=housedoc]').first.click();page.locator('#f-title').fill('Autovalúo de prueba');page.locator('#f-amount').fill('150');page.locator('#f-file').set_input_files({'name':'autovaluo.png','mimeType':'image/png','buffer':open(root+'/icon-192.png','rb').read()});page.locator('#editform button[type=submit]').click();page.wait_for_selector('text=autovaluo.png');assert 'Autovalúo de prueba' in page.locator('main').inner_text()
 with page.expect_download() as dl:page.locator('[data-act=export][data-id=houseDocs]').first.click()
 dl.value.save_as('/tmp/cf_house_docs.zip');assert any('autovaluo.png' in n for n in zipfile.ZipFile('/tmp/cf_house_docs.zip').namelist())
 page.locator('[data-act=nav][data-id=income]').first.click();page.locator('[data-act=contribution]').first.click();page.locator('#f-amount').fill('50');page.locator('#f-person').select_option('Miki');page.locator('#editform button[type=submit]').click();page.wait_for_timeout(100);assert 'Miki' in page.locator('main').inner_text()
 page.locator('[data-act=nav][data-id=docs]').first.click();
 with page.expect_download() as dl:page.locator('[data-act=contractpdf]').first.click()
 dl.value.save_as('/tmp/cf_test.pdf');assert open('/tmp/cf_test.pdf','rb').read(5)==b'%PDF-'
 with page.expect_download() as dl:page.locator('[data-act=export][data-id=excel]').first.click()
 dl.value.save_as('/tmp/cf_test.xlsx');w=load_workbook('/tmp/cf_test.xlsx');assert 'Gastos' in w.sheetnames;assert 'Archivos' in w.sheetnames
 with page.expect_download() as dl:page.locator('[data-act=export][data-id=backup]').first.click()
 dl.value.save_as('/tmp/cf_test.zip');z=zipfile.ZipFile('/tmp/cf_test.zip');assert z.testzip() is None;assert 'datos.json' in z.namelist();assert len([x for x in z.namelist() if x.startswith('archivos/')])==2
 page.locator('[data-act=nav][data-id=settings]').first.click();page.locator('[data-act=closemonth]').click();page.locator('#f-reason').fill('Prueba');page.locator('#editform button[type=submit]').click();page.wait_for_timeout(100);assert 'CERRADO' in page.locator('main').inner_text();page.locator('[data-act=nav][data-id=expenses]').first.click();page.locator('[data-act=expense]').first.click();page.locator('#f-amount').fill('5');page.locator('#editform button[type=submit]').click();assert 'cerrado' in page.locator('#form-error').inner_text();page.locator('#cancel').click()
 page.locator('[data-act=role]').click();assert page.locator('[data-act=expense]').count()==0;assert 'Solo consulta' in page.locator('.side').inner_text();page.locator('#sel-year').select_option('2100');assert '2100' in page.locator('main').inner_text();page.locator('#sel-year').select_option('2026');page.locator('#sel-month').select_option('12');
 page.locator('[data-act=nav][data-id=finance]').first.click();
 for key in ['summary','result','balance','cash','receivable','return','budget','annual']:
  page.locator('[data-act=financetab][data-id='+key+']').click();assert 'No se pudo mostrar' not in page.locator('main').inner_text(),key
 page.set_viewport_size({'width':390,'height':844});page.locator('[data-act=nav][data-id=dashboard]').first.click();page.screenshot(path='/tmp/casa-flores-movil.png',full_page=False)
 assert not errors,errors
 print('OK: 15 unidades, fotos, gasto con boleta, aporte, PDF, XLSX, ZIP, cierre, modo consulta, año 2100 y finanzas. Hojas:',w.sheetnames)
 b.close()
server.shutdown()
