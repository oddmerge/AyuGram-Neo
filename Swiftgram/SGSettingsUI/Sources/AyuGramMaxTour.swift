import Foundation
import UIKit
import Display
import SGSimpleSettings
import SGStrings

// The welcome tour of the MAX look: a logo page and six pages that show a screen each, as the tour in AorusGram does. It
// opens once, the first time the app starts with the MAX look on, and can be skipped.

private let ayuMaxBlue = UIColor(red: 0.176, green: 0.525, blue: 0.941, alpha: 1.0)
private let ayuMaxBackground = UIColor(red: 0.090, green: 0.094, blue: 0.110, alpha: 1.0)
private let ayuMaxSecondary = UIColor(red: 0.62, green: 0.63, blue: 0.67, alpha: 1.0)
private let ayuMaxTourShownKey = "ayuGram.look.maxTourShown"

private struct AyuMaxTourPage {
    let image: String?
    let title: String
    let subtitle: String
}

final class AyuGramMaxTourViewController: UIViewController, UIScrollViewDelegate {
    private let pages: [AyuMaxTourPage]
    private let scrollView = UIScrollView()
    private let pageControl = UIPageControl()
    private let nextButton = UIButton(type: .custom)
    private let skipButton = UIButton(type: .system)
    private let nextTitle: String
    private let startTitle: String

    init(locale: String) {
        func s(_ key: String) -> String {
            return SGLocalizationManager.shared.localizedString(key, locale)
        }
        self.pages = [
            AyuMaxTourPage(image: nil, title: s("Ayu.Max.Tour.1.Title"), subtitle: s("Ayu.Max.Tour.1.Text")),
            AyuMaxTourPage(image: "AorusMaxTourChats", title: s("Ayu.Max.Tour.2.Title"), subtitle: s("Ayu.Max.Tour.2.Text")),
            AyuMaxTourPage(image: "AorusMaxTourDialog", title: s("Ayu.Max.Tour.3.Title"), subtitle: s("Ayu.Max.Tour.3.Text")),
            AyuMaxTourPage(image: "AorusMaxTourCircles", title: s("Ayu.Max.Tour.4.Title"), subtitle: s("Ayu.Max.Tour.4.Text")),
            AyuMaxTourPage(image: "AorusMaxTourCalls", title: s("Ayu.Max.Tour.5.Title"), subtitle: s("Ayu.Max.Tour.5.Text")),
            AyuMaxTourPage(image: "AorusMaxTourChannels", title: s("Ayu.Max.Tour.6.Title"), subtitle: s("Ayu.Max.Tour.6.Text")),
            AyuMaxTourPage(image: "AorusMaxTourProfile", title: s("Ayu.Max.Tour.7.Title"), subtitle: s("Ayu.Max.Tour.7.Text"))
        ]
        self.nextTitle = s("Ayu.Max.Tour.Next")
        self.startTitle = s("Ayu.Max.Tour.Start")
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .fullScreen
        self.skipButton.setTitle(s("Ayu.Max.Tour.Skip"), for: .normal)
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = ayuMaxBackground
        self.overrideUserInterfaceStyle = .dark

        self.scrollView.isPagingEnabled = true
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.delegate = self
        self.scrollView.bounces = false
        self.view.addSubview(self.scrollView)

        self.pageControl.numberOfPages = self.pages.count
        self.pageControl.currentPageIndicatorTintColor = .white
        self.pageControl.pageIndicatorTintColor = UIColor.white.withAlphaComponent(0.28)
        self.pageControl.isUserInteractionEnabled = false
        self.view.addSubview(self.pageControl)

        self.nextButton.backgroundColor = ayuMaxBlue
        self.nextButton.layer.cornerRadius = 26.0
        self.nextButton.layer.cornerCurve = .continuous
        self.nextButton.titleLabel?.font = .systemFont(ofSize: 17.0, weight: .semibold)
        self.nextButton.setTitleColor(.white, for: .normal)
        self.nextButton.addTarget(self, action: #selector(self.nextPressed), for: .touchUpInside)
        self.view.addSubview(self.nextButton)

        self.skipButton.setTitleColor(ayuMaxSecondary, for: .normal)
        self.skipButton.titleLabel?.font = .systemFont(ofSize: 16.0, weight: .medium)
        self.skipButton.addTarget(self, action: #selector(self.finish), for: .touchUpInside)
        self.view.addSubview(self.skipButton)

        for page in self.pages {
            self.scrollView.addSubview(self.makePage(page))
        }
        self.updateButtons()
    }

    private func makePage(_ page: AyuMaxTourPage) -> UIView {
        let container = UIView()
        let image = UIImageView()
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 26.0
        image.layer.cornerCurve = .continuous
        image.layer.borderWidth = 1.0
        image.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
        image.tag = 1
        if let name = page.image, let path = Bundle.main.path(forResource: name, ofType: "jpg") {
            image.image = UIImage(contentsOfFile: path)
        } else if let path = Bundle.main.path(forResource: "AorusMaxLogo", ofType: "png") {
            image.image = UIImage(contentsOfFile: path)
            image.contentMode = .scaleAspectFit
            image.layer.cornerRadius = 0.0
            image.layer.borderWidth = 0.0
            if let wordmarkPath = Bundle.main.path(forResource: "AorusMaxWordmark", ofType: "png") {
                let wordmark = UIImageView(image: UIImage(contentsOfFile: wordmarkPath))
                wordmark.contentMode = .scaleAspectFit
                wordmark.tag = 4
                container.addSubview(wordmark)
            }
        }
        container.addSubview(image)
        let title = UILabel()
        title.font = .systemFont(ofSize: 27.0, weight: .bold)
        title.textColor = .white
        title.textAlignment = .center
        title.numberOfLines = 2
        title.text = page.title
        title.tag = 2
        container.addSubview(title)
        let subtitle = UILabel()
        subtitle.font = .systemFont(ofSize: 16.0, weight: .regular)
        subtitle.textColor = ayuMaxSecondary
        subtitle.textAlignment = .center
        subtitle.numberOfLines = 0
        subtitle.text = page.subtitle
        subtitle.tag = 3
        container.addSubview(subtitle)
        return container
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = self.view.bounds
        let insets = self.view.safeAreaInsets
        self.scrollView.frame = bounds
        self.scrollView.contentSize = CGSize(width: bounds.width * CGFloat(self.pages.count), height: bounds.height)
        let bottomBlock: CGFloat = 52.0 + 18.0 + 28.0 + 18.0 + insets.bottom
        let textBlock: CGFloat = 130.0
        let imageTop = insets.top + 54.0
        let imageHeight = max(120.0, bounds.height - imageTop - bottomBlock - textBlock - 12.0)
        let imageWidth = min(bounds.width - 72.0, imageHeight * 390.0 / 867.0)
        for (index, view) in self.scrollView.subviews.enumerated() where index < self.pages.count {
            view.frame = CGRect(x: bounds.width * CGFloat(index), y: 0.0, width: bounds.width, height: bounds.height)
            let isLogo = self.pages[index].image == nil
            if let image = view.viewWithTag(1) {
                if isLogo {
                    image.frame = CGRect(x: floor((bounds.width - 120.0) / 2.0), y: imageTop + floor((imageHeight - 190.0) / 2.0), width: 120.0, height: 120.0)
                    view.viewWithTag(4)?.frame = CGRect(x: floor((bounds.width - 170.0) / 2.0), y: image.frame.maxY + 22.0, width: 170.0, height: 46.0)
                } else {
                    image.frame = CGRect(x: floor((bounds.width - imageWidth) / 2.0), y: imageTop, width: imageWidth, height: imageHeight)
                }
            }
            let titleY = imageTop + imageHeight + 24.0
            view.viewWithTag(2)?.frame = CGRect(x: 28.0, y: titleY, width: bounds.width - 56.0, height: 34.0)
            if let subtitle = view.viewWithTag(3) as? UILabel {
                let size = subtitle.sizeThatFits(CGSize(width: bounds.width - 64.0, height: 120.0))
                subtitle.frame = CGRect(x: 32.0, y: titleY + 40.0, width: bounds.width - 64.0, height: min(80.0, ceil(size.height)))
            }
        }
        self.skipButton.sizeToFit()
        self.skipButton.frame = CGRect(x: bounds.width - self.skipButton.frame.width - 24.0, y: insets.top + 12.0, width: self.skipButton.frame.width, height: 34.0)
        self.nextButton.frame = CGRect(x: 24.0, y: bounds.height - insets.bottom - 18.0 - 52.0, width: bounds.width - 48.0, height: 52.0)
        self.pageControl.frame = CGRect(x: 0.0, y: self.nextButton.frame.minY - 40.0, width: bounds.width, height: 28.0)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.updateButtons()
    }

    private var currentPage: Int {
        let width = max(1.0, self.scrollView.bounds.width)
        return max(0, min(self.pages.count - 1, Int(round(self.scrollView.contentOffset.x / width))))
    }

    private func updateButtons() {
        let page = self.currentPage
        self.pageControl.currentPage = page
        let last = page == self.pages.count - 1
        self.nextButton.setTitle(last ? self.startTitle : self.nextTitle, for: .normal)
        self.skipButton.alpha = last ? 0.0 : 1.0
    }

    @objc private func nextPressed() {
        let page = self.currentPage
        if page >= self.pages.count - 1 {
            self.finish()
        } else {
            self.scrollView.setContentOffset(CGPoint(x: self.scrollView.bounds.width * CGFloat(page + 1), y: 0.0), animated: true)
        }
    }

    @objc private func finish() {
        UserDefaults.standard.set(true, forKey: ayuMaxTourShownKey)
        self.dismiss(animated: true)
    }
}

/// Opens the tour once, the first time the app starts with the MAX look on.
func ayuGramPresentMaxTourIfNeeded(locale: String) {
    if !AyuGramLook.isMax || UserDefaults.standard.bool(forKey: ayuMaxTourShownKey) {
        return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
        guard !UserDefaults.standard.bool(forKey: ayuMaxTourShownKey), let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else {
            return
        }
        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        top.present(AyuGramMaxTourViewController(locale: locale), animated: true)
    }
}

/// Lets the tour show again, as it does when the MAX look is switched on after having been off.
func ayuGramResetMaxTour() {
    UserDefaults.standard.set(false, forKey: ayuMaxTourShownKey)
}
