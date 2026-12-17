// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

// Draft design: one cross-subscription template that can deploy either SACA or EDU topology.
targetScope = 'subscription'

@description('Scenario profile to deploy.')
@allowed([
  'saca'
  'edu'
])
param scenario string = 'saca'

@description('Unique number preserved in community/enclave/workload naming; limited so generated names stay within resource name limits.')
@minLength(1)
@maxLength(8)
param uniqueNumber string = '100'

@description('Azure region for general resources (community endpoints, shared infra).')
param location string = deployment().location

@description('Azure region for dedicated hub + enclave VNets.')
param hubAndEnclaveRegion string = location

@description('Subscription ID for community resources.')
param communitySubscriptionId string = subscription().subscriptionId

@description('Resource group name for community resources.')
@minLength(1)
@maxLength(90)
param communityResourceGroupName string = 'rg-uscg-community-${scenario}-${uniqueNumber}'

@description('Whether to deploy resources into one shared resource group or separate community and enclave resource groups.')
@allowed([
  'one'
  'two'
])
param resourceGroupLayout string = 'two'

@description('Resource group name for enclave resources when using the two-resource-group layout.')
@minLength(1)
@maxLength(90)
param enclaveResourceGroupName string = 'rg-ae2-enclaves-${scenario}-${uniqueNumber}'

@description('Optional subscription ID for enclave resources in the two-resource-group layout. Leave blank to use the community subscription. The one-resource-group layout always uses the community subscription.')
param enclaveSubscriptionId string = ''

@description('Community resource name. Defaults to cmt-{scenario}-hub-{uniqueNumber}.')
@minLength(3)
@maxLength(30)
param communityName string = format('cmt-{0}-hub-{1}', scenario, uniqueNumber)

@description('AVD enclave name. Defaults to ve-avd-{uniqueNumber}.')
@minLength(3)
@maxLength(30)
@metadata({
  displayName: 'AVD enclave name'
})
param avdEnclaveName string = 've-avd-${uniqueNumber}'

@description('Shared enclave name. Defaults to ve-shared-{uniqueNumber}.')
@minLength(3)
@maxLength(30)
@metadata({
  displayName: 'Shared enclave name'
})
param sharedEnclaveName string = 've-shared-${uniqueNumber}'

@description('Project 1 enclave name. Defaults to ve-project1-{uniqueNumber}.')
@minLength(3)
@maxLength(30)
@metadata({
  displayName: 'Project 1 enclave name'
})
param project1EnclaveName string = 've-project1-${uniqueNumber}'

@description('Project 2 enclave name. Defaults to ve-project2-{uniqueNumber}.')
@minLength(3)
@maxLength(30)
@metadata({
  displayName: 'Project 2 enclave name'
})
param project2EnclaveName string = 've-project2-${uniqueNumber}'

@description('Address space for the community.')
param communityAddressSpace string = '10.0.0.0/16'

@description('Enclave network size.')
@metadata({
  displayName: 'Enclave network size'
})
@allowed([
  'small'
  'medium'
  'large'
  'custom'
])
param enclaveNetworkSize string = 'small'

@description('Whether to deploy transit hub.')
param deployTransitHub bool = true

@description('Transit hub name.')
param transitHubName string = 'th-external'

@description('Transit hub connection type.')
param transitHubConnectionType ('VPN' | 'ExpressRoute' | 'Peering') = 'VPN'

@description('Scale units for VPN/ExpressRoute transit hub.')
param transitHubScaleUnits int = 2

@description('Remote VNet resource ID when transitHubConnectionType is Peering.')
param transitHubRemoteVnetId string = ''

@description('Community endpoint rule update mode.')
param communityEndpointUpdateMode ('Automatic' | 'Manual') = 'Automatic'

@description('Enclave endpoint rule update mode.')
param enclaveEndpointUpdateMode ('Automatic' | 'Manual') = 'Automatic'

@description('Dedicated hub name used by all enclave VNets.')
param dedicatedHubName string = 'dh-enclaves'

@description('Dedicated hub designation.')
@allowed([
  'Pooled'
  'Reserved'
])
param dedicatedHubDesignation string = 'Pooled'

@description('Service Catalog resource name.')
param serviceCatalogName string = 'sc-${scenario}-${uniqueNumber}'

@description('Enable workload deployment in each enclave.')
param deployWorkload bool = true

@description('Whether subnets can communicate with each other in every enclave.')
param allowSubnetCommunication bool = false

@description('Whether Azure Bastion is enabled in every enclave.')
param bastionEnabled bool = false

@description('Whether enclave-specific policy overrides are applied.')
param allowEnclavePolicyOverrides bool = false

@description('Require approval for community endpoint updates.')
param requireCommunityEndpointUpdateApproval bool = false

@description('Require approval for community maintenance mode changes.')
param requireCommunityMaintenanceModeApproval bool = false

@description('Require approval for connection creation on the community.')
param requireCommunityConnectionCreationApproval bool = false

@description('Require approval for connection updates on the community.')
param requireCommunityConnectionUpdateApproval bool = false

@description('Require approval for enclave creation on the community.')
param requireEnclaveCreationApproval bool = false

@description('Require approval for enclave endpoint updates on the community.')
param requireCommunityEnclaveEndpointUpdateApproval bool = false

@description('Require approval for enclave maintenance mode changes on the community.')
param requireCommunityEnclaveMaintenanceModeApproval bool = false

@description('Require approval for connection creation on each enclave.')
param requireEnclaveConnectionCreationApproval bool = false

@description('Require approval for connection updates on each enclave.')
param requireEnclaveConnectionUpdateApproval bool = false

@description('Require approval for endpoint updates on each enclave.')
param requireEnclaveEndpointUpdateApproval bool = false

@description('Require approval for maintenance mode changes on each enclave.')
param requireEnclaveMaintenanceModeApproval bool = false

@description('Minimum approvers required by approval settings. Must be between 1 and 5 even when an approval policy is NotRequired.')
@minValue(1)
@maxValue(5)
param minimumRequiredApprovers int = 1

@description('Tags applied to resources.')
param tags object = {
  'created-by': 'deploy-azure-enclave2-draft'
  'deploy-scenario': scenario
}

var effectiveEnclaveNames = [
  avdEnclaveName
  sharedEnclaveName
  project1EnclaveName
  project2EnclaveName
]
var effectiveCommunityName = trim(communityName)
var uniqueToken = substring(uniqueString(deployment().name, location), 0, 4)

var transitOptions = transitHubConnectionType == 'Peering'
  ? {
      type: 'Peering'
      params: {
        remoteVirtualNetworkId: transitHubRemoteVnetId
      }
    }
  : {
      type: transitHubConnectionType == 'ExpressRoute' ? 'ExpressRoute' : 'Gateway'
      params: {
        scaleUnits: transitHubScaleUnits
      }
    }

var sacaEnclaveDefinitions = [
  {
    nameSuffix: 'identity'
    workloadNamePrefix: 'id-adds'
    workloadResourceGroupPrefix: 'id-adds'
    tags: {
      department: 'CommunitySharedServices'
      company: 'CommunityOversight'
    }
  }
  {
    nameSuffix: 'operations'
    workloadNamePrefix: 'operations'
    workloadResourceGroupPrefix: 'operations'
    tags: {
      department: 'CommunityOpsDept'
      company: 'CommunityOversight'
    }
  }
  {
    nameSuffix: 'shared'
    workloadNamePrefix: 'shared-apps'
    workloadResourceGroupPrefix: 'shared-apps'
    tags: {
      department: 'CommunitySharedServices'
      company: 'CommunityOversight'
    }
  }
  {
    nameSuffix: 'mission'
    workloadNamePrefix: 'mission-apps'
    workloadResourceGroupPrefix: 'mission-apps'
    tags: {
      department: 'mission'
      company: 'TBD'
    }
  }
]

var eduEnclaveDefinitions = [
  {
    nameSuffix: 'proj1'
    workloadNamePrefix: 'project1'
    workloadResourceGroupPrefix: 'project1'
    tags: {
      department: 'ResearchProject1Dept'
      company: 'ResearchProject1Company'
    }
  }
  {
    nameSuffix: 'proj2'
    workloadNamePrefix: 'project2'
    workloadResourceGroupPrefix: 'project2'
    tags: {
      department: 'ResearchProject2Dept'
      company: 'ResearchProject2Company'
    }
  }
  {
    nameSuffix: 'shared'
    workloadNamePrefix: 'shared'
    workloadResourceGroupPrefix: 'shared'
    tags: {
      department: 'SharedServicesDept'
      company: 'SharedServicesCompany'
    }
  }
  {
    nameSuffix: 'Enterp'
    workloadNamePrefix: 'enterp'
    workloadResourceGroupPrefix: 'enterp'
    tags: {
      department: 'EnterpriseDept'
      company: 'EnterpriseCompany'
    }
  }
]

var enclaveDefinitions = scenario == 'saca' ? sacaEnclaveDefinitions : eduEnclaveDefinitions
var effectiveEnclaveSubscriptionId = resourceGroupLayout == 'one' || empty(trim(enclaveSubscriptionId)) ? communitySubscriptionId : trim(enclaveSubscriptionId)
var effectiveEnclaveResourceGroupName = resourceGroupLayout == 'one' ? communityResourceGroupName : enclaveResourceGroupName
var standardSubnetConfigurations = [
  {
    subnetName: 'PrivateEndpointSubnet'
    networkPrefixSize: 26
  }
  {
    subnetName: 'WorkloadSubnet'
    networkPrefixSize: 26
  }
  {
    subnetName: 'AppSubnet'
    networkPrefixSize: 26
  }
]
var communityApprovalSettings = {
  communityEndpointUpdate: {
    approvalPolicy: requireCommunityEndpointUpdateApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  communityMaintenanceMode: {
    approvalPolicy: requireCommunityMaintenanceModeApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  connectionCreation: {
    approvalPolicy: requireCommunityConnectionCreationApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  connectionUpdate: {
    approvalPolicy: requireCommunityConnectionUpdateApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  enclaveCreation: {
    approvalPolicy: requireEnclaveCreationApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  enclaveEndpointUpdate: {
    approvalPolicy: requireCommunityEnclaveEndpointUpdateApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  enclaveMaintenanceMode: {
    approvalPolicy: requireCommunityEnclaveMaintenanceModeApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
}
var enclaveApprovalSettings = {
  connectionCreation: {
    approvalPolicy: requireEnclaveConnectionCreationApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  connectionUpdate: {
    approvalPolicy: requireEnclaveConnectionUpdateApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  enclaveEndpointUpdate: {
    approvalPolicy: requireEnclaveEndpointUpdateApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
  enclaveMaintenanceMode: {
    approvalPolicy: requireEnclaveMaintenanceModeApproval ? 'Required' : 'NotRequired'
    mandatoryApprovers: []
    minimumApproversRequired: minimumRequiredApprovers
  }
}
var governedServices = [
  { serviceId: 'AKS', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'AppService', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'ContainerRegistry', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'CosmosDB', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'KeyVault', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'MicrosoftSQL', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'Monitoring', option: 'NotApplicable', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'PostgreSQL', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'ServiceBus', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'Storage', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'AzureFirewalls', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'Insights', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'Logic', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'PrivateDNSZones', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
  { serviceId: 'DataConnectors', option: 'Allow', enforcement: 'Enabled', policyAction: 'Enforce' }
]
module communityResourceGroup './modules/newResourceGroup.bicep' = {
  scope: subscription(communitySubscriptionId)
  name: 'rg-community-${scenario}-${uniqueNumber}'
  params: {
    resourceGroupName: communityResourceGroupName
    location: location
    resourceGroupTags: tags
  }
}

module community './modules/community.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-community-${scenario}-${uniqueNumber}'
  params: {
    communityName: effectiveCommunityName
    addressSpace: communityAddressSpace
    location: location
    tags: tags
    maintenanceModeConfiguration: {
      mode: 'Off'
      justification: 'Off'
      principals: []
    }
    approvalSettings: communityApprovalSettings
    governedServiceList: governedServices
    policyOverride: allowEnclavePolicyOverrides ? 'Enclave' : null
  }
  dependsOn: [
    communityResourceGroup
  ]
}

module serviceCatalog './modules/service-catalog.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-service-catalog-${scenario}-${uniqueNumber}'
  params: {
    serviceCatalogName: serviceCatalogName
    location: location
    tags: tags
  }
  dependsOn: [
    community
  ]
}

module dedicatedHub './modules/dedicated-hub.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-dedicatedhub-${dedicatedHubName}-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    dedicatedHubName: dedicatedHubName
    designation: dedicatedHubDesignation
    location: hubAndEnclaveRegion
    tags: tags
  }
}

module enclaveResourceGroup './modules/newResourceGroup.bicep' = if (resourceGroupLayout == 'two') {
  scope: subscription(effectiveEnclaveSubscriptionId)
  name: 'rg-enclaves-${scenario}-${uniqueNumber}'
  params: {
    resourceGroupName: enclaveResourceGroupName
    location: hubAndEnclaveRegion
    resourceGroupTags: tags
  }
}

module enclaves './modules/enclave.bicep' = [for (enclaveDef, i) in enclaveDefinitions: {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-enclave-${scenario}-${uniqueNumber}-${enclaveDef.nameSuffix}'
  params: {
    communityResourceId: community.outputs.resourceId
    enclaveName: effectiveEnclaveNames[i]
    networkSize: enclaveNetworkSize
    location: hubAndEnclaveRegion
    dedicatedHubResourceId: dedicatedHub.outputs.dedicatedHubResourceId
    allowSubnetCommunication: allowSubnetCommunication
    bastionEnabled: bastionEnabled
    tags: union(tags, enclaveDef.tags)
    subnetConfigurationsList: standardSubnetConfigurations
    approvalSettings: enclaveApprovalSettings
    maintenanceModeConfiguration: {
      mode: 'Off'
      justification: 'Off'
      principals: []
    }
    deployWorkload: deployWorkload
    workloadNames: [
      'wl-${enclaveDef.workloadNamePrefix}-${uniqueNumber}-${uniqueToken}'
    ]
    workloadResourceGroupName: 'rg-${enclaveDef.workloadResourceGroupPrefix}-${uniqueNumber}-${uniqueToken}'
  }
  dependsOn: [
    communityResourceGroup
    enclaveResourceGroup
  ]
}]

module transitHub './modules/transit-hub.bicep' = if (deployTransitHub) {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-transithub-${transitHubName}-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    transitHubName: transitHubName
    transitOption: transitOptions
    location: hubAndEnclaveRegion
    tags: tags
  }
  dependsOn: [
    enclaves[0]
  ]
}

module communityEndpointRules './endpoints/community-endpoint-rules.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'load-community-endpoint-rules-${uniqueNumber}'
  params: {
    transitHubResourceId: deployTransitHub ? transitHub!.outputs.transitHubResourceId : ''
  }
}

module communityEndpointExternal './modules/community-endpoint.bicep' = if (deployTransitHub) {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ce-external-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    communityEndpointName: 'ce-external-community-${uniqueNumber}'
    location: location
    tags: tags
    communityEndpointRuleCollection: communityEndpointRules.outputs.externalCommunityEndpointRules
    updateMode: communityEndpointUpdateMode
  }
}

module communityEndpointDataSource './modules/community-endpoint.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ce-data-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    communityEndpointName: 'ce-data-source-${uniqueNumber}'
    location: location
    tags: tags
    communityEndpointRuleCollection: communityEndpointRules.outputs.dataSourceEndpointRules
    updateMode: communityEndpointUpdateMode
  }
}

module communityEndpointDefaultPortal './modules/community-endpoint.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ce-default-portal-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    communityEndpointName: 'defaultPortal'
    location: location
    tags: tags
    communityEndpointRuleCollection: concat(
      communityEndpointRules.outputs.azurePortalEndpointRules,
      communityEndpointRules.outputs.serviceCatalogEndpointRules
    )
    updateMode: communityEndpointUpdateMode
  }
}

module communityEndpointWindowsUpdates './modules/community-endpoint.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ce-win-updates-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    communityEndpointName: 'ce-win-updates-${uniqueNumber}'
    location: location
    tags: tags
    communityEndpointRuleCollection: communityEndpointRules.outputs.windowsUpdateEndpointRules
    updateMode: communityEndpointUpdateMode
  }
}

module communityEndpointWinget './modules/community-endpoint.bicep' = {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ce-winget-${uniqueNumber}'
  params: {
    communityName: community.outputs.name
    communityEndpointName: 'ce-winget-${uniqueNumber}'
    location: location
    tags: tags
    communityEndpointRuleCollection: communityEndpointRules.outputs.wingetEndpointRules
    updateMode: communityEndpointUpdateMode
  }
}

module enclaveEndpointSacaIdentity './modules/enclave-endpoint.bicep' = if (scenario == 'saca') {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-ee-identity-${uniqueNumber}'
  params: {
    enclaveName: enclaves[0].outputs.name
    endpointName: 'ee-ADDS'
    location: location
    tags: tags
    updateMode: enclaveEndpointUpdateMode
    rules: [
      {
        endpointRuleName: 'ADDS-TCP'
        destination: enclaves[0].outputs.enclaveAddressSpace
        ports: '53,88,135,138,139,389,445,464,636,686,3268-3269,5722,9389,49152-65535'
        protocols: [
          'TCP'
        ]
      }
      {
        endpointRuleName: 'ADDS-UDP'
        destination: enclaves[0].outputs.enclaveAddressSpace
        ports: '53,389'
        protocols: [
          'UDP'
        ]
      }
    ]
  }
}

module enclaveEndpointEduShared './modules/enclave-endpoint.bicep' = if (scenario == 'edu') {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-ee-shared-${uniqueNumber}'
  params: {
    enclaveName: enclaves[2].outputs.name
    endpointName: 'ee-shared'
    location: location
    tags: tags
    updateMode: enclaveEndpointUpdateMode
    rules: [
      {
        endpointRuleName: 'AVD'
        destination: filter(enclaves[2].outputs.enclaveSubnetConfig, s => s.subnetName == 'WorkloadSubnet')[0].addressPrefix
        ports: '53,88,135,138,139,389,445,464,636,686,3268-3269,5722,9389,49152-65535'
        protocols: [
          'TCP'
        ]
      }
    ]
  }
}

module enclaveEndpointEduProject1 './modules/enclave-endpoint.bicep' = if (scenario == 'edu') {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-ee-project1-${uniqueNumber}'
  params: {
    enclaveName: enclaves[0].outputs.name
    endpointName: 'ee-project1-data'
    location: location
    tags: tags
    updateMode: enclaveEndpointUpdateMode
    rules: [
      {
        endpointRuleName: 'Project1-Data'
        destination: filter(enclaves[0].outputs.enclaveSubnetConfig, s => s.subnetName == 'WorkloadSubnet')[0].addressPrefix
        ports: '443'
        protocols: [
          'TCP'
        ]
      }
    ]
  }
}

var communityEndpointResourceIds = [
  communityEndpointDataSource.outputs.communityEndpointResourceId
  communityEndpointDefaultPortal.outputs.communityEndpointResourceId
  communityEndpointWindowsUpdates.outputs.communityEndpointResourceId
  communityEndpointWinget.outputs.communityEndpointResourceId
  deployTransitHub ? communityEndpointExternal!.outputs.communityEndpointResourceId : ''
]
var portalConnectionDefinitions = [for (enclaveDef, i) in enclaveDefinitions: {
  enclaveIndex: i
  endpointIndex: 1
  connectionName: 'ec-${toLower(enclaveDef.nameSuffix)}-portal-${uniqueNumber}'
  includeAllSubnets: false
}]
var windowsUpdateConnectionDefinitions = [for (enclaveDef, i) in enclaveDefinitions: {
  enclaveIndex: i
  endpointIndex: 2
  connectionName: 'ec-${toLower(enclaveDef.nameSuffix)}-winupd-${uniqueNumber}'
  includeAllSubnets: true
}]
var wingetConnectionDefinitions = [for (enclaveDef, i) in enclaveDefinitions: {
  enclaveIndex: i
  endpointIndex: 3
  connectionName: 'ec-${toLower(enclaveDef.nameSuffix)}-winget-${uniqueNumber}'
  includeAllSubnets: false
}]
var scenarioCommunityConnectionDefinitions = scenario == 'saca'
  ? [
      {
        enclaveIndex: 2
        endpointIndex: 0
        connectionName: 'ec-shared-data-${uniqueNumber}'
        includeAllSubnets: false
      }
      {
        enclaveIndex: 2
        endpointIndex: 4
        connectionName: 'ec-shared-ext-${uniqueNumber}'
        includeAllSubnets: false
      }
    ]
  : [
      {
        enclaveIndex: 2
        endpointIndex: 4
        connectionName: 'ec-shared-ext-${uniqueNumber}'
        includeAllSubnets: false
      }
    ]
var communityConnectionDefinitions = concat(
  portalConnectionDefinitions,
  windowsUpdateConnectionDefinitions,
  wingetConnectionDefinitions,
  scenarioCommunityConnectionDefinitions
)

module communityEndpointConnections './modules/enclave-connection.bicep' = [for (connectionDef, i) in communityConnectionDefinitions: if (connectionDef.endpointIndex != 4 || deployTransitHub) {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-ec-${i}-${uniqueNumber}'
  params: {
    communityResourceId: community.outputs.resourceId
    sourceResourceId: enclaves[connectionDef.enclaveIndex].outputs.enclaveResourceId
    destinationResourceId: communityEndpointResourceIds[connectionDef.endpointIndex]
    sourceAddressSpace: connectionDef.includeAllSubnets
      ? '${join(map(enclaves[connectionDef.enclaveIndex].outputs.enclaveSubnetConfig, s => s.addressPrefix), ', ')}, ${split(enclaves[connectionDef.enclaveIndex].outputs.managedAddressSpace, '/')[0]}/26'
      : filter(enclaves[connectionDef.enclaveIndex].outputs.enclaveSubnetConfig, s => s.subnetName == 'WorkloadSubnet')[0].addressPrefix
    location: location
    connectionName: connectionDef.connectionName
    tags: tags
  }
}]

var sacaIdentityConnectionDefinitions = [
  { enclaveIndex: 1, suffix: 'ops' }
  { enclaveIndex: 2, suffix: 'shared' }
  { enclaveIndex: 3, suffix: 'mission' }
]

module sacaIdentityConnections './modules/enclave-connection.bicep' = [for (connectionDef, i) in sacaIdentityConnectionDefinitions: if (scenario == 'saca') {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-ec-${connectionDef.suffix}-id-${uniqueNumber}'
  params: {
    communityResourceId: community.outputs.resourceId
    sourceResourceId: enclaves[connectionDef.enclaveIndex].outputs.enclaveResourceId
    destinationResourceId: enclaveEndpointSacaIdentity!.outputs.endpointId
    sourceAddressSpace: filter(enclaves[connectionDef.enclaveIndex].outputs.enclaveSubnetConfig, s => s.subnetName == 'WorkloadSubnet')[0].addressPrefix
    location: location
    connectionName: 'ec-${connectionDef.suffix}-id-${uniqueNumber}'
    tags: tags
  }
}]

module eduProject1Connection './modules/enclave-connection.bicep' = if (scenario == 'edu') {
  scope: resourceGroup(effectiveEnclaveSubscriptionId, effectiveEnclaveResourceGroupName)
  name: 'deploy-ec-enterp-proj1-${uniqueNumber}'
  params: {
    communityResourceId: community.outputs.resourceId
    sourceResourceId: enclaves[3].outputs.enclaveResourceId
    destinationResourceId: enclaveEndpointEduProject1!.outputs.endpointId
    sourceAddressSpace: filter(enclaves[3].outputs.enclaveSubnetConfig, s => s.subnetName == 'WorkloadSubnet')[0].addressPrefix
    location: location
    connectionName: 'ec-enterp-proj1-${uniqueNumber}'
    tags: tags
  }
}

module transitHubToSacaIdentity './modules/enclave-connection.bicep' = if (deployTransitHub && scenario == 'saca') {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ec-transit-identity-${uniqueNumber}'
  params: {
    communityResourceId: community.outputs.resourceId
    sourceResourceId: transitHub!.outputs.transitHubResourceId
    destinationResourceId: enclaveEndpointSacaIdentity!.outputs.endpointId
    sourceAddressSpace: '172.16.18.0/24'
    location: location
    connectionName: 'ec-ext-id-${uniqueNumber}'
    tags: tags
  }
}

module transitHubToEduShared './modules/enclave-connection.bicep' = if (deployTransitHub && scenario == 'edu') {
  scope: resourceGroup(communitySubscriptionId, communityResourceGroupName)
  name: 'deploy-ec-transit-shared-${uniqueNumber}'
  params: {
    communityResourceId: community.outputs.resourceId
    sourceResourceId: transitHub!.outputs.transitHubResourceId
    destinationResourceId: enclaveEndpointEduShared!.outputs.endpointId
    sourceAddressSpace: '172.16.18.0/24'
    location: location
    connectionName: 'ec-ext-shared-${uniqueNumber}'
    tags: tags
  }
}

@description('Draft output: scenario deployed by deploy-azure-enclave2.')
output selectedScenario string = scenario

@description('Resource ID of the deployed community.')
output communityResourceId string = community.outputs.resourceId

@description('Resource ID of the Service Catalog in the community resource group.')
output serviceCatalogResourceId string = serviceCatalog.outputs.serviceCatalogResourceId

@description('Resource ID of the dedicated hub used by enclaves.')
output dedicatedHubResourceId string = dedicatedHub.outputs.dedicatedHubResourceId

@description('Resource IDs of deployed enclaves.')
output enclaveResourceIds array = [for i in range(0, length(enclaveDefinitions)): enclaves[i].outputs.enclaveResourceId]

@description('Resource IDs of workload resources created under enclaves.')
output workloadResourceIds array = [for i in range(0, length(enclaveDefinitions)): enclaves[i].outputs.workloadResourceIds]

@description('Resource ID of the transit hub when enabled.')
output transitHubResourceId string = deployTransitHub ? transitHub!.outputs.transitHubResourceId : ''
