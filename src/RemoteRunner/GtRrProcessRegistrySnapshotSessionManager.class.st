"
I stand in for a session manager whose snapshot never ends: the caller of {{gtMethod:SessionManager>>#snapshot:andQuit:}} keeps waiting for it, see {{gtMethod:GtRrProcessRegistryExamples>>#snapshotCallerIsNotSuspended}}.
"
Class {
	#name : #GtRrProcessRegistrySnapshotSessionManager,
	#superclass : #SessionManager,
	#instVars : [
		'snapshotStarted',
		'snapshotRelease',
		'snapshotProcess'
	],
	#category : #'RemoteRunner-Examples'
}

{ #category : #initialization }
GtRrProcessRegistrySnapshotSessionManager >> initialize [
	super initialize.
	snapshotStarted := Semaphore new
]

{ #category : #'snapshot and quit' }
GtRrProcessRegistrySnapshotSessionManager >> launchSnapshot: save andQuit: quit [
	"Stand in for the snapshot: record the process that takes it and wait forever, so that the caller of #snapshot:andQuit: keeps waiting for the snapshot to end, see #terminateSnapshot"
	snapshotProcess := Processor activeProcess.
	snapshotStarted signal.
	Semaphore new wait
]

{ #category : #accessing }
GtRrProcessRegistrySnapshotSessionManager >> snapshotStarted [
	"Answer the semaphore signalled once the snapshot has started"
	^snapshotStarted
]

{ #category : #actions }
GtRrProcessRegistrySnapshotSessionManager >> terminateSnapshot [
	snapshotProcess ifNotNil: [:aProcess | aProcess terminate]
]
