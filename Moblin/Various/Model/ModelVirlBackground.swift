import Foundation

extension Model {
    func stopVirlForBackground() {
        virlState.followsAfterBackground = virlFollow.on
        setFollowMe(on: false)
        subjectFollower.disconnect()
        if voice.on {
            stopVoiceTalk()
        }
        if discord.on {
            virlState.discordAfterBackground = true
            virlState.leftCallInBackground = discord.isInChannel()
            stopDiscord()
        }
    }

    func resumeVirlAfterBackground() {
        if virlState.followsAfterBackground {
            virlState.followsAfterBackground = false
            setFollowMe(on: true)
        }
        if virlState.discordAfterBackground {
            virlState.discordAfterBackground = false
            startDiscord()
        }
        if virlState.leftCallInBackground {
            virlState.leftCallInBackground = false
            makeToast(title: String(localized: "You left the Discord call when the app closed"),
                      subTitle: String(localized: "Join again from the Discord page."))
        }
    }
}
