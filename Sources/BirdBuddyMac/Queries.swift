import Foundation

/// GraphQL documents copied verbatim from pybirdbuddy (MIT-0),
/// https://github.com/jhansche/pybirdbuddy — see README attribution.
/// The watching* livestream documents are from barloew/birdbuddy-livestream
/// (MIT), https://github.com/barloew/birdbuddy-livestream.
/// (Multiline literals are flush-left so the query text is byte-exact.)
enum Queries {
static let signIn = """
mutation emailSignIn($emailSignInInput: EmailSignInInput!) {
  authEmailSignIn(emailSignInInput: $emailSignInInput) {
    ... on Auth {
      ...AuthInitFields
      __typename
    }
    ... on Problem {
      ...ProblemFields
      __typename
    }
    __typename
  }
}

fragment AuthInitFields on Auth {
  ...AuthFields
  me {
    ...MeInitFields
    __typename
  }
  __typename
}

fragment AuthFields on Auth {
  accessToken
  refreshToken
  __typename
}

fragment MeInitFields on Me {
  user {
    ...UserFields
    __typename
  }
  feeders {
    ... on FeederForMember {
      ...ListMemberFeederFields
      __typename
    }
    ... on FeederForOwner {
      ...MeFeederForOwnerFields
      __typename
    }
    ... on FeederForMemberPending {
      ...FeederForMemberPendingFields
      __typename
    }
    __typename
  }
  ...MeHaveCollectionsFields
  __typename
}

fragment UserFields on User {
  avatarUrl
  email
  id
  name
  signInType
  __typename
}

fragment ListMemberFeederFields on FeederForMember {
  ...ListFeederFields
  locationCity
  locationCountry
  ownerName
  __typename
}

fragment ListFeederFields on FeederForPrivate {
  battery {
    charging
    percentage
    state
    __typename
  }
  food {
    state
    __typename
  }
  id
  name
  signal {
    state
    value
    __typename
  }
  state
  temperature {
    value
    __typename
  }
  __typename
}

fragment MeFeederForOwnerFields on FeederForOwner {
  ...ListOwnerFeederFields
  ...SingleOwnerFeederAdditionalFields
  __typename
}

fragment ListOwnerFeederFields on FeederForOwner {
  ...ListFeederFields
  availableFirmwareVersion
  firmwareVersion
  invitationsAvailable
  offGrid
  audioEnabled
  powerProfile
  presenceUpdatedAt
  serialNumber
  members {
    ...FeederMemberFields
    __typename
  }
  location {
    city
    country
    __typename
  }
  __typename
}

fragment FeederMemberFields on FeederMember {
  accessDate
  accessLocation
  confirmed
  id
  memberName
  memberEmail
  __typename
}

fragment SingleOwnerFeederAdditionalFields on FeederForOwner {
  frequency
  lowBatteryNotification
  lowFoodNotification
  invitations {
    ...FeederInvitationFields
    __typename
  }
  offGrid
  serialNumber
  temperature {
    value
    __typename
  }
  __typename
}

fragment FeederInvitationFields on FeederInvitation {
  id
  token
  __typename
}

fragment FeederForMemberPendingFields on FeederForMemberPending {
  id
  name
  __typename
}

fragment MeHaveCollectionsFields on Me {
  haveCollections
  __typename
}

fragment ProblemFields on Problem {
  items {
    field
    kind
    __typename
  }
  __typename
}
"""
static let refreshAuthToken = """
mutation authRefreshToken($refreshTokenInput: RefreshTokenInput!) {
  authRefreshToken(refreshTokenInput: $refreshTokenInput) {
    ...AuthFields
    __typename
  }
}
fragment AuthFields on Auth {
  accessToken
  refreshToken
  __typename
}
"""
static let me = """
query me {
  me {
    user {
      ...UserFields
      __typename
    }
    settings {
      ...SettingsFields
      __typename
    }
    feeders {
      ... on FeederForMember {
        ...ListMemberFeederFields
        __typename
      }
      ... on FeederForOwner {
        ...ListOwnerFeederFields
        __typename
      }
      ... on FeederForMemberPending {
        ...FeederForMemberPendingFields
        __typename
      }
      __typename
    }
    __typename
  }
}
fragment UserFields on User {
  avatarUrl
  email
  id
  name
  signInType
  __typename
}
fragment SettingsFields on Settings {
  notificationDisabled
  __typename
}
fragment ListMemberFeederFields on FeederForMember {
  ...ListFeederFields
  locationCity
  locationCountry
  ownerName
  __typename
}
fragment ListFeederFields on FeederForPrivate {
  battery {
    charging
    percentage
    state
    __typename
  }
  food {
    state
    __typename
  }
  id
  name
  signal {
    state
    value
    __typename
  }
  state
  temperature {
    value
    __typename
  }
  __typename
}
fragment ListOwnerFeederFields on FeederForOwner {
  ...ListFeederFields
  availableFirmwareVersion
  firmwareVersion
  serialNumber
  invitationsAvailable
  offGrid
  audioEnabled
  powerProfile
  presenceUpdatedAt
  members {
    ...FeederMemberFields
    __typename
  }
  location {
    city
    country
    __typename
  }
  __typename
}
fragment FeederMemberFields on FeederMember {
  accessDate
  accessLocation
  confirmed
  id
  memberName
  memberEmail
  __typename
}
fragment FeederForMemberPendingFields on FeederForMemberPending {
  id
  name
  __typename
}
"""
static let feed = """
query meFeed($first: Int, $last: Int, $after: String, $before: String) {
  me {
    feed(first: $first, last: $last, after: $after, before: $before) {
      ...FeedConnectionFields
      __typename
    }
    __typename
  }
}
fragment FeedConnectionFields on FeedConnection {
  edges {
    cursor
    node {
      ...AnyFeedItemFields
      __typename
    }
    __typename
  }
  pageInfo {
    hasNextPage
    endCursor
    __typename
  }
  __typename
}
fragment AnyFeedItemFields on AnyFeedItem {
  ... on FeedItem {
    id
    createdAt
    __typename
  }
  ... on FeedItemFeederInvitationConfirmed {
    ...FeederInvitationConfirmedFields
    __typename
  }
  ... on FeedItemFeederInvitationDeclined {
    ...FeederInvitationDeclinedFields
    __typename
  }
  ... on FeedItemFeederMemberDeleted {
    ...FeederMemberDeletedFields
    __typename
  }
  ... on FeedItemMediaLiked {
    ...MediaLikedFields
    __typename
  }
  ... on FeedItemSpeciesSighting {
    ...SpeciesSightingFields
    __typename
  }
  ... on FeedItemSpeciesUnlocked {
    ...SpeciesUnlockedFields
    __typename
  }
  ... on FeedItemMysteryVisitorNotRecognized {
    ...MysteryVisitorNotRecognizedFields
    __typename
  }
  ... on FeedItemMysteryVisitorResolved {
    ...MysteryVisitorResolvedFields
    __typename
  }
  ... on FeedItemCollectedPostcard {
    ...CollectedPostcardFields
    __typename
  }
  ... on FeedItemNewPostcard {
    ...NewPostcardFields
    __typename
  }
  __typename
}
fragment CollectedPostcardFields on FeedItemCollectedPostcard {
  ...FeedItemFields
  expiresAt
  hasNewSpecies
  hasMysteryVisitor
  medias {
    ...MediaFullFields
    __typename
  }
  species {
    ...SpeciesAnyListFields
    __typename
  }
  __typename
}
fragment FeederInvitationConfirmedFields on FeedItemFeederInvitationConfirmed {
  ...FeedItemFields
  approvedByUsername
  feeder {
    id
    name
    __typename
  }
  __typename
}
fragment FeedItemFields on FeedItem {
  id
  createdAt
  __typename
}
fragment FeederInvitationDeclinedFields on FeedItemFeederInvitationDeclined {
  ...FeedItemFields
  declinedByUsername
  feederName
  __typename
}
fragment FeederMemberDeletedFields on FeedItemFeederMemberDeleted {
  ...FeedItemFields
  removedByUsername
  feederName
  __typename
}
fragment MediaLikedFields on FeedItemMediaLiked {
  ...FeedItemFields
  numberOfLikes
  collection {
    ...AnyCollectionMainListFields
    __typename
  }
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment AnyCollectionMainListFields on AnyCollection {
  ... on CollectionBird {
    ...CollectionMainListBirdFields
    __typename
  }
  ... on CollectionMysteryVisitor {
    ...CollectionMainListFields
    __typename
  }
  __typename
}
fragment CollectionMainListBirdFields on CollectionBird {
  ...CollectionMainListFields
  species {
    ...SpeciesAnyListFields
    __typename
  }
  __typename
}
fragment CollectionMainListFields on Collection {
  id
  coverCollectionMedia {
    ...CollectionMediaFields
    __typename
  }
  markedAsNew
  visitsAllTime
  visitLastTime
  previewMedia {
    ...GalleryPreviewImagesFields
    __typename
  }
  __typename
}
fragment CollectionMediaFields on CollectionMedia {
  id
  feederName
  liked
  likes
  isShared
  locationCity
  locationCountry
  owning
  ownerName
  origin
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment MediaFullFields on Media {
  id
  createdAt
  thumbnailUrl
  ... on MediaImage {
    contentUrl(size: ORIGINAL)
    __typename
  }
  ... on MediaVideo {
    contentUrl(size: ORIGINAL)
    __typename
  }
  __typename
}
fragment GalleryPreviewImagesFields on CollectionMedia {
  media {
    thumbnailUrl
    __typename
  }
  __typename
}
fragment SpeciesAnyListFields on AnySpecies {
  ... on SpeciesBird {
    ...SpeciesListFields
    isUnofficialName
    mapUrl
    __typename
  }
  ... on SpeciesBirdFamily {
    ...SpeciesListFields
    __typename
  }
  ... on SpeciesBirdGenus {
    ...SpeciesListFields
    __typename
  }
  ... on SpeciesBirdOrder {
    ...SpeciesListFields
    __typename
  }
  __typename
}
fragment SpeciesListFields on Species {
  id
  iconUrl
  name
  __typename
}
fragment SpeciesSightingFields on FeedItemSpeciesSighting {
  ...FeedItemFields
  collection {
    ...AnyCollectionMainListFields
    __typename
  }
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment SpeciesUnlockedFields on FeedItemSpeciesUnlocked {
  ...FeedItemFields
  collection {
    ...AnyCollectionMainListFields
    __typename
  }
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment MysteryVisitorNotRecognizedFields on FeedItemMysteryVisitorNotRecognized {
  ...FeedItemFields
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment MysteryVisitorResolvedFields on FeedItemMysteryVisitorResolved {
  ...FeedItemFields
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment NewPostcardFields on FeedItemNewPostcard {
  ...FeedItemFields
  __typename
}
"""
static let collections = """
query meCollections {
  me {
    collections {
      ...AnyCollectionMainListFields
      __typename
    }
    __typename
  }
}
fragment AnyCollectionMainListFields on AnyCollection {
  ... on CollectionBird {
    ...CollectionMainListBirdFields
    __typename
  }
  ... on CollectionMysteryVisitor {
    ...CollectionMainListFields
    __typename
  }
  __typename
}
fragment CollectionMainListBirdFields on CollectionBird {
  ...CollectionMainListFields
  species {
    ...SpeciesAnyListFields
    __typename
  }
  __typename
}
fragment CollectionMainListFields on Collection {
  id
  coverCollectionMedia {
    ...CollectionMediaFields
    __typename
  }
  markedAsNew
  visitsAllTime
  visitLastTime
  previewMedia {
    ...GalleryPreviewImagesFields
    __typename
  }
  __typename
}
fragment CollectionMediaFields on CollectionMedia {
  id
  feederName
  liked
  likes
  isShared
  locationCity
  locationCountry
  owning
  ownerName
  origin
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment MediaFullFields on Media {
  id
  createdAt
  thumbnailUrl
  ... on MediaImage {
    contentUrl(size: ORIGINAL)
    __typename
  }
  ... on MediaVideo {
    contentUrl(size: ORIGINAL)
    __typename
  }
  __typename
}
fragment GalleryPreviewImagesFields on CollectionMedia {
  media {
    thumbnailUrl
    __typename
  }
  __typename
}
fragment SpeciesAnyListFields on AnySpecies {
  ... on SpeciesBird {
    ...SpeciesListFields
    isUnofficialName
    mapUrl
    __typename
  }
  ... on SpeciesBirdFamily {
    ...SpeciesListFields
    __typename
  }
  ... on SpeciesBirdGenus {
    ...SpeciesListFields
    __typename
  }
  ... on SpeciesBirdOrder {
    ...SpeciesListFields
    __typename
  }
  __typename
}
fragment SpeciesListFields on Species {
  id
  iconUrl
  name
  __typename
}
"""
static let collectionsMedia = """
query meCollectionsMedia($collectionId: ID!, $first: Int, $orderBy: MediaOrderByInput, $last: Int, $after: String, $before: String) {
  collection(collectionId: $collectionId) {
    ... on CollectionBird {
      id
      media(
        first: $first
        orderBy: $orderBy
        last: $last
        after: $after
        before: $before
      ) {
        ...CollectionMediaConnectionFields
      }
    }
    ... on CollectionMysteryVisitor {
      id
      media(
        first: $first
        orderBy: $orderBy
        last: $last
        after: $after
        before: $before
      ) {
        ...CollectionMediaConnectionFields
      }
    }
  }
}
fragment CollectionMediaConnectionFields on CollectionMediaConnection {
  edges {
    node {
      ...CollectionMediaFields
    }
  }
  pageInfo {
    hasNextPage
    endCursor
  }
}
fragment CollectionMediaFields on CollectionMedia {
  id
  feederName
  liked
  likes
  isShared
  locationCity
  locationCountry
  owning
  ownerName
  origin
  media {
    ...MediaFullFields
    __typename
  }
  __typename
}
fragment MediaFullFields on Media {
  id
  createdAt
  thumbnailUrl
  ... on MediaImage {
    contentUrl(size: ORIGINAL)
    __typename
  }
  ... on MediaVideo {
    contentUrl(size: ORIGINAL)
    __typename
  }
  __typename
}
"""
static let postcardReanalyze = """

mutation ReanalyzePostcard($feedItemId: ID!) {
  inferenceExternalPostcardReanalyze(feedItemId: $feedItemId) {
    updatedFeedItem {
      __typename
      ... on FeedItemNewPostcard {
        id
        createdAt
        inferenceConfidenceLevel
        inferenceExecutionMode
        inferenceType
        reanalyzeAvailability
        feeder {
          __typename
          ... on Feeder {
            id
            name
          }
        }
        medias {
          __typename
          id
          createdAt
          thumbnailUrl
          ... on MediaImage {
            contentUrl(size: ORIGINAL)
            __typename
          }
          ... on MediaVideo {
            contentUrl(size: ORIGINAL)
            __typename
          }
        }
        sightingReportPreview {
          sightings {
            __typename
            ... on SightingRecognizedBird {
              species {
                __typename
                ... on Species {
                  id
                  name
                }
              }
            }
            ... on SightingRecognizedBirdUnlocked {
              species {
                __typename
                ... on Species {
                  id
                  name
                }
              }
            }
          }
        }
      }
    }
  }
}

"""
static let postcardCollect = """
mutation postcardCollect(
  $feedItemId: ID!, $postcardCollectInput: PostcardCollectInput
) {
  postcardCollect(feedItemId: $feedItemId, input: $postcardCollectInput) {
    postcardCollectedDetails {
      isFirstCollectedPostcard
    }
    collectedPostcard {
      ...CollectedPostcardFields
    }
  }
}

fragment CollectedPostcardFields on FeedItemCollectedPostcard {
  __typename
  id
  createdAt
  hasMysteryVisitor
  hasNewSpecies
  inferenceExecutionMode
  inferenceType
  mediaSpeciesNameIdentificationConfidenceLevel
  species {
    id
    name
  }
  mediaSpeciesAssignedName {
    id
    name
    markedAsNew
    species {
      id
      name
    }
  }
  medias {
    __typename
    id
    createdAt
    thumbnailUrl
    ... on MediaImage {
      contentUrl(size: ORIGINAL)
      __typename
    }
    ... on MediaVideo {
      contentUrl(size: ORIGINAL)
      __typename
    }
  }
}
"""

static let watchingStart = """
mutation watchingStart($startWatchingInput: StartWatchingInput!) {
  watchingStartV2(startWatchingInput: $startWatchingInput) {
    ... on WatchingActiveResult {
      watching { streamUrl ...WatchingFields __typename }
      __typename
    }
    ... on WatchingStartInProgressResult {
      watching { streamUrl ...WatchingFields __typename }
      __typename
    }
    ... on WatchingFailedResult {
      failedReason
      watching { ...WatchingFields __typename }
      __typename
    }
    __typename
  }
}

fragment WatchingFields on Watching {
  id
  state
  feeder {
    ...FeederFields
    __typename
  }
  __typename
}

fragment FeederFields on Feeder {
  id
  name
  state
  version
  ... on FeederForPrivate {
    supportsWebRTC
    supportsLivestreamSnapshot
    __typename
  }
  __typename
}
"""

static let watchingStartCheck = """
mutation watchingStartCheck($startWatchingInput: StartWatchingInput!) {
  watchingStartCheck(startWatchingInput: $startWatchingInput) {
    ... on WatchingActiveResult {
      watching { streamUrl ...WatchingFields __typename }
      __typename
    }
    ... on WatchingStartInProgressResult {
      watching { streamUrl ...WatchingFields __typename }
      __typename
    }
    ... on WatchingFailedResult {
      failedReason
      watching { ...WatchingFields __typename }
      __typename
    }
    __typename
  }
}

fragment WatchingFields on Watching {
  id
  state
  feeder {
    ...FeederFields
    __typename
  }
  __typename
}

fragment FeederFields on Feeder {
  id
  name
  state
  version
  ... on FeederForPrivate {
    supportsWebRTC
    supportsLivestreamSnapshot
    __typename
  }
  __typename
}
"""

static let watchingKeep = """
mutation watchingActiveKeep {
  watchingActiveKeep { ...WatchingFields __typename }
}

fragment WatchingFields on Watching {
  id
  state
  feeder {
    ...FeederFields
    __typename
  }
  __typename
}

fragment FeederFields on Feeder {
  id
  name
  state
  version
  ... on FeederForPrivate {
    supportsWebRTC
    supportsLivestreamSnapshot
    __typename
  }
  __typename
}
"""

static let watchingStop = """
mutation watchingActiveStop {
  watchingActiveStop { ...WatchingFields imageUrls __typename }
}

fragment WatchingFields on Watching {
  id
  state
  feeder {
    ...FeederFields
    __typename
  }
  __typename
}

fragment FeederFields on Feeder {
  id
  name
  state
  version
  ... on FeederForPrivate {
    supportsWebRTC
    supportsLivestreamSnapshot
    __typename
  }
  __typename
}
"""

static let watchingCooldown = """
mutation watchingCooldown {
  watchingCooldown {
    ... on Success { success }
    ... on Problem { items { field kind __typename } }
    __typename
  }
}
"""
}
