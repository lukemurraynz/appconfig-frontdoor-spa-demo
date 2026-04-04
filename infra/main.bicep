targetScope = 'resourceGroup'

@description('The environment name used to derive globally unique resource names.')
param environmentName string

@description('Azure region for regional resources. Front Door resources are global.')
param location string = resourceGroup().location

@description('Optional tags to apply to resources.')
param tags object = {}

@description('Optional name of an existing Azure Front Door profile to reuse. Leave empty to create a dedicated profile for this environment.')
param sharedFrontDoorProfileName string = ''

@description('Optional resource group containing the shared Azure Front Door profile. Defaults to the current resource group when omitted.')
param sharedFrontDoorResourceGroupName string = ''

@description('Optional subscription containing the shared Azure Front Door profile. Defaults to the current deployment subscription when empty.')
param sharedFrontDoorSubscriptionId string = ''

var suffix = toLower(uniqueString(subscription().subscriptionId, resourceGroup().id, environmentName))
var environmentToken = take(replace(replace(toLower(environmentName), '_', '-'), '.', '-'), 12)
var useSharedFrontDoorProfile = !empty(sharedFrontDoorProfileName)
var appConfigName = 'appcs${take(suffix, 18)}'
var staticWebAppName = 'swa-${take(suffix, 18)}'
var frontDoorProfileName = useSharedFrontDoorProfile ? sharedFrontDoorProfileName : 'afd2-${take(suffix, 18)}'
var frontDoorProfileResourceGroupName = !empty(sharedFrontDoorResourceGroupName)
  ? sharedFrontDoorResourceGroupName
  : resourceGroup().name
// Resolve the subscription: an explicit override takes precedence; otherwise use the current deployment subscription.
var frontDoorProfileSubscriptionId = !empty(sharedFrontDoorSubscriptionId)
  ? sharedFrontDoorSubscriptionId
  : subscription().subscriptionId
var frontDoorEndpointName = 'ep2-${take(suffix, 18)}'
var webOriginGroupName = 'web-${environmentToken}-${take(suffix, 8)}'
var configOriginGroupName = 'cfg-${environmentToken}-${take(suffix, 8)}'
var staticWebAppSupportedLocations = [
  'westus2'
  'centralus'
  'eastus2'
  'westeurope'
  'eastasia'
]
var normalizedLocation = toLower(location)
var staticWebAppLocation = contains(staticWebAppSupportedLocations, normalizedLocation)
  ? normalizedLocation
  : 'eastasia'

resource appConfig 'Microsoft.AppConfiguration/configurationStores@2025-06-01-preview' = {
  name: appConfigName
  location: location
  dependsOn: useSharedFrontDoorProfile
    ? []
    : [
        frontDoorProfile
      ]
  sku: {
    name: 'standard'
  }
  properties: {
    azureFrontDoor: {
      resourceId: frontDoorProfileRef.id
    }
  }
  tags: tags
}

resource staticWebApp 'Microsoft.Web/staticSites@2023-12-01' = {
  name: staticWebAppName
  location: staticWebAppLocation
  sku: {
    name: 'Standard'
    tier: 'Standard'
  }
  properties: {}
  tags: union(tags, {
    'azd-service-name': 'web'
  })
}

resource frontDoorProfile 'Microsoft.Cdn/profiles@2025-04-15' = if (!useSharedFrontDoorProfile) {
  name: frontDoorProfileName
  location: 'global'
  sku: {
    name: 'Standard_AzureFrontDoor'
  }
  identity: {
    type: 'SystemAssigned'
  }
  tags: tags
}

resource frontDoorProfileRef 'Microsoft.Cdn/profiles@2025-04-15' existing = {
  name: frontDoorProfileName
  scope: resourceGroup(frontDoorProfileSubscriptionId, frontDoorProfileResourceGroupName)
}

module frontDoorEnvironment './modules/frontdoor-environment.bicep' = {
  name: 'frontDoorEnvironment-${environmentToken}'
  scope: resourceGroup(frontDoorProfileSubscriptionId, frontDoorProfileResourceGroupName)
  dependsOn: useSharedFrontDoorProfile
    ? []
    : [
        frontDoorProfile
      ]
  params: {
    frontDoorProfileName: frontDoorProfileName
    frontDoorEndpointName: frontDoorEndpointName
    webOriginGroupName: webOriginGroupName
    configOriginGroupName: configOriginGroupName
    staticWebAppHostName: staticWebApp.properties.defaultHostname
    appConfigHostName: '${appConfig.name}.azconfig.io'
  }
}

resource appConfigReaderRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(appConfig.id, frontDoorProfileRef.id, 'app-config-data-reader')
  scope: appConfig
  dependsOn: useSharedFrontDoorProfile
    ? []
    : [
        frontDoorProfile
      ]
  properties: {
    principalId: frontDoorProfileRef.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '516239f1-63e1-4d78-a4de-a74fb236a071'
    )
  }
}

output FRONTDOOR_ENDPOINT string = frontDoorEnvironment.outputs.FRONTDOOR_ENDPOINT
output FRONTDOOR_PROFILE_NAME string = frontDoorProfileName
output FRONTDOOR_PROFILE_RESOURCE_GROUP string = frontDoorProfileResourceGroupName
output FRONTDOOR_PROFILE_SUBSCRIPTION_ID string = frontDoorProfileSubscriptionId
output FRONTDOOR_SHARED_PROFILE bool = useSharedFrontDoorProfile
output APP_CONFIG_NAME string = appConfig.name
output STATIC_WEB_APP_NAME string = staticWebApp.name
output STATIC_WEB_APP_LOCATION string = staticWebAppLocation
