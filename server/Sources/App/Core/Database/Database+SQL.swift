import Fluent
import SQLKit

extension Database {
    /// The SQLKit view of this database. Dalil only runs on Postgres, so this never fails in practice.
    var sql: any SQLDatabase {
        get throws {
            guard let sql = self as? any SQLDatabase else {
                throw APIError(.internalServerError, .internal, "Database does not support SQL.")
            }
            return sql
        }
    }

    /// Runs raw DDL statements in order (used by migrations for indexes, triggers and constraints).
    func execute(_ statements: [SQLQueryString]) async throws {
        let sql = try self.sql
        for statement in statements {
            try await sql.raw(statement).run()
        }
    }
}
