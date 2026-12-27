//
//  UIViewExtensions.swift
//  HandDrawingSwiftMetal
//
//  Created by Eisuke Kusachi on 2024/03/09.
//

import UIKit

extension UIView {

    @discardableResult
    func instantiateNib(bundle: Bundle = .module) -> Bool {
        let nibName = String(describing: type(of: self))
        guard let nib = bundle.loadNibNamed(nibName, owner: self, options: nil)?.first as? UIView else {
            return false
        }
        nib.frame = bounds
        nib.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(nib)
        return true
    }

}
