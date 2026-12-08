uid: 36a4c921-59dc-42b0-8fa2-5c9fd2bb2da1
label: AiSrvAdmin
rootPath: Fudd/AiSrvAdmin/build
locales: [en]
libs:
- DynRoutes: js/dynRouter.js
- Natives: aisrvadmin
db:
  dbname: DB_NAME
  user: DB_USER
  host: DB_HOST
  password: DB_PASSWORD
functions:
- id: home
  action:
    FileVerbatim: app/index.html
- id: aisBrowse
  action:
    Function:
      DynRoutes: aisBrowse
- id: aisSaveProvider
  action:
    Function:
      DynRoutes: aisSaveProvider
- id: aisPlanned
  action:
    Function:
      DynRoutes: aisPlanned
- id: aisOverview
  action:
    Function:
      DynRoutes: aisOverview
- id: aisRefreshOverview
  action:
    Function:
      DynRoutes: aisRefreshOverview
