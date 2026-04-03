targetScope = 'resourceGroup'

@description('The environment name used to derive globally unique resource names.')
param environmentName string

@description('Azure region for regional resources. Front Door resources are global.')
param location string = resourceGroup().location

@description('Optional tags to apply to resources.')
param tags object = {}

var suffix = toLower(uniqueString(subscription().subscriptionId, resourceGroup().id, environmentName))
var appConfigName = 'appcs${take(suffix, 18)}'
var staticWebAppName = 'swa-${take(suffix, 18)}'
var frontDoorProfileName = 'afd-${take(suffix, 18)}'
var frontDoorEndpointName = 'ep-${take(suffix, 18)}'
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

resource appConfig 'Microsoft.AppConfiguration/configurationStores@2024-05-01' = {
  name: appConfigName
  location: location
  sku: {
    name: 'standard'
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
  tags: union(tags, {
    'azd-service-name': 'web'
  })
}

resource frontDoorProfile 'Microsoft.Cdn/profiles@2024-02-01' = {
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

resource frontDoorEndpoint 'Microsoft.Cdn/profiles/afdEndpoints@2024-02-01' = {
  parent: frontDoorProfile
  name: frontDoorEndpointName
  location: 'global'
  properties: {
    enabledState: 'Enabled'
  }
}

resource webOriginGroup 'Microsoft.Cdn/profiles/originGroups@2024-02-01' = {
  parent: frontDoorProfile
  name: 'web-origins'
  properties: {
    healthProbeSettings: {
      probeIntervalInSeconds: 120
      probePath: '/'
      probeProtocol: 'Https'
      probeRequestType: 'GET'
    }
    loadBalancingSettings: {
      additionalLatencyInMilliseconds: 0
      sampleSize: 4
      successfulSamplesRequired: 3
    }
    sessionAffinityState: 'Disabled'
  }
}

resource webOrigin 'Microsoft.Cdn/profiles/originGroups/origins@2024-02-01' = {
  parent: webOriginGroup
  name: 'swa-origin'
  properties: {
    enabledState: 'Enabled'
    hostName: staticWebApp.properties.defaultHostname
    httpPort: 80
    httpsPort: 443
    originHostHeader: staticWebApp.properties.defaultHostname
    priority: 1
    weight: 1000
  }
}

resource configOriginGroup 'Microsoft.Cdn/profiles/originGroups@2024-02-01' = {
  parent: frontDoorProfile
  name: 'config-origins'
  properties: {
    healthProbeSettings: {
      probeIntervalInSeconds: 120
      probePath: '/health'
      probeProtocol: 'Https'
      probeRequestType: 'GET'
    }
    loadBalancingSettings: {
      additionalLatencyInMilliseconds: 0
      sampleSize: 4
      successfulSamplesRequired: 3
    }
    sessionAffinityState: 'Disabled'
  }
}

resource configOrigin 'Microsoft.Cdn/profiles/originGroups/origins@2024-02-01' = {
  parent: configOriginGroup
  name: 'appconfig-origin'
  properties: {
    enabledState: 'Enabled'
    hostName: '${appConfig.name}.azconfig.io'
    httpPort: 80
    httpsPort: 443
    originHostHeader: '${appConfig.name}.azconfig.io'
    priority: 1
    weight: 1000
  }
}

resource webRoute 'Microsoft.Cdn/profiles/afdEndpoints/routes@2024-02-01' = {
  parent: frontDoorEndpoint
  name: 'web-route'
  dependsOn: [
    webOrigin
  ]
  properties: {
    enabledState: 'Enabled'
    forwardingProtocol: 'MatchRequest'
    httpsRedirect: 'Enabled'
    linkToDefaultDomain: 'Enabled'
    originGroup: {
      id: webOriginGroup.id
    }
    patternsToMatch: [
      '/*'
    ]
    supportedProtocols: [
      'Http'
      'Https'
    ]
  }
}

resource configRoute 'Microsoft.Cdn/profiles/afdEndpoints/routes@2024-02-01' = {
  parent: frontDoorEndpoint
  name: 'appconfig-route'
  dependsOn: [
    configOrigin
  ]
  properties: {
    enabledState: 'Enabled'
    forwardingProtocol: 'MatchRequest'
    httpsRedirect: 'Enabled'
    linkToDefaultDomain: 'Enabled'
    originGroup: {
      id: configOriginGroup.id
    }
    patternsToMatch: [
      '/kv/*'
      '/labels/*'
    ]
    supportedProtocols: [
      'Http'
      'Https'
    ]
  }
}

resource appConfigReaderRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(appConfig.id, frontDoorProfile.id, 'app-config-data-reader')
  scope: appConfig
  properties: {
    principalId: frontDoorProfile.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId(
      'Microsoft.Authorization/roleDefinitions',
      '516239f1-63e1-4d78-a4de-a74fb236a071'
    )
  }
}

output FRONTDOOR_ENDPOINT string = 'https://${frontDoorEndpoint.properties.hostName}'
output APP_CONFIG_NAME string = appConfig.name
output STATIC_WEB_APP_NAME string = staticWebApp.name
output STATIC_WEB_APP_LOCATION string = staticWebAppLocation
