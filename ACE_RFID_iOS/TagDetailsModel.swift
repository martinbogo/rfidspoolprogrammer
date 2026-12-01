//
//  TagDetailsModel.swift
//  Spool Programmer
//
//  What a read found on a tag
//

import Foundation

struct TagDetails {
    let uid: String
    let tagType: String
    /// User memory of the tag in bytes
    let capacity: Int
    let readDate: Date
    /// Nil for an empty tag
    let data: RFIDTagData?
    
    var formattedReadDate: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: readDate, relativeTo: Date())
    }
}
