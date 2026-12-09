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
- id: aisProvision
  action:
    Function:
      DynRoutes: aisProvision
- id: aisActivity
  action:
    Function:
      DynRoutes: aisActivity
- id: aisActivityFilter
  action:
    Function:
      DynRoutes: aisActivityFilter
- id: aisActivityPage
  action:
    Function:
      DynRoutes: aisActivityPage
- id: aisRequestDetail
  action:
    Function:
      DynRoutes: aisRequestDetail
- id: aisAdminEditor
  action:
    Function:
      DynRoutes: aisAdminEditor
- id: aisAdminSave
  action:
    Function:
      DynRoutes: aisAdminSave
- id: aisResourceEditor
  action:
    Function:
      DynRoutes: aisResourceEditor
- id: aisResourceSave
  action:
    Function:
      DynRoutes: aisResourceSave
- id: aisConsumerEditor
  action:
    Function:
      DynRoutes: aisConsumerEditor
- id: aisConsumerSave
  action:
    Function:
      DynRoutes: aisConsumerSave
- id: aisConsumption
  action:
    Function:
      DynRoutes: aisConsumption
- id: aisRefreshConsumption
  action:
    Function:
      DynRoutes: aisRefreshConsumption
- id: aisPricingEditor
  action:
    Function:
      DynRoutes: aisPricingEditor
- id: aisPricingSave
  action:
    Function:
      DynRoutes: aisPricingSave
- id: aisFinance
  action:
    Function:
      DynRoutes: aisFinance
- id: aisRefreshFinance
  action:
    Function:
      DynRoutes: aisRefreshFinance
- id: aisCostBasis
  action:
    Function:
      DynRoutes: aisCostBasis
- id: aisCostLookup
  action:
    Function:
      DynRoutes: aisCostLookup
- id: aisBudgetSave
  action:
    Function:
      DynRoutes: aisBudgetSave
- id: aisSimulateCost
  action:
    Function:
      DynRoutes: aisSimulateCost
- id: aisAssets
  action:
    Function:
      DynRoutes: aisAssets
- id: aisAssetFilter
  action:
    Function:
      DynRoutes: aisAssetFilter
- id: aisAssetPage
  action:
    Function:
      DynRoutes: aisAssetPage
- id: aisAssetDetail
  action:
    Function:
      DynRoutes: aisAssetDetail
- id: aisAssetSave
  action:
    Function:
      DynRoutes: aisAssetSave
- id: aisAssetAccess
  action:
    Function:
      DynRoutes: aisAssetAccess
