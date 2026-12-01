"
I am announced when a {{gtClass:GtRrWorkerManager}} reaches its failure limit within the configured failure window. Failed spawns and unplanned exits before the worker is first assigned a task count toward the limit. See {{gtMethod:GtRrWorkerManager>>checkFailuresAt:}}.

With automatic restart enabled, the manager can still replace workers the runner stopped deliberately or assigned a task. On a running manager whose restarts have stopped, {{gtMethod:GtRemoteRunner>>retryWorkerStartup}} clears the recorded failures, resets the restart stop flag, wakes the watchdog, and announces {{gtClass:GtRrWorkerRestartsResumedAnnouncement}}. Automatic restart must still be enabled to replace failed workers.

I carry the reason, recorded failures, pool size, number of worker processes still running, and the log reference and last error line of the most recent indexed failure when available. See {{gtMethod:GtRrWorkerRestartsStoppedAnnouncement>>description}}.
"
Class {
	#name : #GtRrWorkerRestartsStoppedAnnouncement,
	#superclass : #GtRemoteRunnerAnnouncement,
	#instVars : [
		'reason',
		'failures',
		'poolSize',
		'runningWorkerCount',
		'lastLogFile',
		'lastErrorLine'
	],
	#category : #'RemoteRunner-Announcements'
}

{ #category : #printing }
GtRrWorkerRestartsStoppedAnnouncement >> description [
	"Answer a description of the stopped restarts for the user"

	^ String streamContents: [ :aStream |
		aStream
			<< reason;
			<< ', ';
			print: runningWorkerCount;
			<< ' of ';
			print: poolSize;
			<< ' workers were still running'.
		lastErrorLine ifNotNil: [ 
			aStream
				<< '. Last worker error: ';
				<< lastErrorLine ].
		lastLogFile ifNotNil: [ 
			aStream
				<< '. Last worker log: ';
				<< lastLogFile fullName ] ]
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> failures [
	"Answer the failures that stopped restarts as time -> worker index associations. A failed spawn has a nil index."

	^ failures
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> failures: aCollection [

	failures := aCollection
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> lastErrorLine [
	"Answer the last error line for the most recent failure with a worker index, or nil if unavailable."

	^ lastErrorLine
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> lastErrorLine: aStringOrNil [

	lastErrorLine := aStringOrNil
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> lastLogFile [
	"Answer the stdout / stderr log file reference for the most recent failure with a worker index, or nil if none has an index."

	^ lastLogFile
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> lastLogFile: aFileReference [

	lastLogFile := aFileReference
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> poolSize [

	^ poolSize
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> poolSize: anInteger [

	poolSize := anInteger
]

{ #category : #printing }
GtRrWorkerRestartsStoppedAnnouncement >> printOneLineContentsOn: aStream [

	aStream << self description
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> reason [
	"Answer a description of why the worker restarts were stopped"
	^reason
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> reason: aString [
	reason := aString
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> runningWorkerCount [
	"Answer the number of worker processes that were still running when the restarts were stopped"

	^ runningWorkerCount
]

{ #category : #accessing }
GtRrWorkerRestartsStoppedAnnouncement >> runningWorkerCount: anInteger [

	runningWorkerCount := anInteger
]
