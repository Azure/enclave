// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

@description('The name of the Service Catalog resource.')
param serviceCatalogName string

@description('The location of the Service Catalog resource.')
param location string

@description('Tags applied to the Service Catalog resource.')
param tags object = {}

resource serviceCatalog 'Microsoft.Mission/serviceCatalogs@2026-11-01-preview' = {
  name: serviceCatalogName
  location: location
  tags: tags
  // On creation, omitting services selects all offered services; an empty array selects none.
  properties: {}
}

@description('The resource ID of the created Service Catalog.')
output serviceCatalogResourceId string = serviceCatalog.id
