import Foundation

nonisolated struct GraphQLRequest: Encodable, Sendable {
    let query: String
    let variables: [String: String]
}

nonisolated struct GraphQLResponse<Payload: Decodable & Sendable>: Decodable, Sendable {
    nonisolated struct Failure: Decodable, Sendable {
        let message: String
    }

    let data: Payload?
    let errors: [Failure]?
}

nonisolated struct ZoneTrafficPayload: Decodable, Sendable {
    let viewer: Viewer

    nonisolated struct Viewer: Decodable, Sendable {
        let zones: [Zone]
    }

    nonisolated struct Zone: Decodable, Sendable {
        let totals: [Totals]
        let series: [Point]
    }

    nonisolated struct Totals: Decodable, Sendable {
        let sum: Sum
        let uniq: Uniques?
    }

    nonisolated struct Uniques: Decodable, Sendable {
        let uniques: Int?
    }

    nonisolated struct Sum: Decodable, Sendable {
        let requests: Int?
        let bytes: Int64?
        let cachedBytes: Int64?
        let cachedRequests: Int?
        let threats: Int?
        let pageViews: Int?
        let responseStatusMap: [Status]?
        let countryMap: [Country]?
        let contentTypeMap: [ContentType]?
    }

    nonisolated struct Status: Decodable, Sendable {
        let edgeResponseStatus: Int
        let requests: Int
    }

    nonisolated struct Country: Decodable, Sendable {
        let clientCountryName: String
        let requests: Int
        let bytes: Int64?
        let threats: Int?
    }

    nonisolated struct ContentType: Decodable, Sendable {
        let edgeResponseContentTypeName: String
        let requests: Int
        let bytes: Int64?
    }

    nonisolated struct Point: Decodable, Sendable {
        nonisolated struct Dimensions: Decodable, Sendable {
            /// A timestamp for hourly data and a `yyyy-MM-dd` day for daily data.
            let timeslot: Date
        }

        nonisolated struct PointSum: Decodable, Sendable {
            let requests: Int?
            let bytes: Int64?
        }

        let dimensions: Dimensions
        let sum: PointSum
    }
}

nonisolated struct WorkersUsagePayload: Decodable, Sendable {
    let viewer: Viewer

    nonisolated struct Viewer: Decodable, Sendable {
        let accounts: [Account]
    }

    nonisolated struct Account: Decodable, Sendable {
        let month: [Group]?
        let today: [Group]?
    }

    nonisolated struct Group: Decodable, Sendable {
        let sum: Sum?
        let quantiles: Quantiles?
    }

    nonisolated struct Sum: Decodable, Sendable {
        let requests: Int?
        let errors: Int?
        let subrequests: Int?
        let cpuTimeUs: Double?
    }

    nonisolated struct Quantiles: Decodable, Sendable {
        let cpuTimeP50: Double?
    }
}
